#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Catalog','Readiness','RunStatus','ReadList','SaveList','StartRun','UpgradeAll','Tool')][string]$CommandName,
    [string]$Operation,
    [string]$Selection,
    [string]$Path,
    [string]$RunId,
    [string]$DataRoot
)
$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$catalogScript = Join-Path $PSScriptRoot 'WingetCatalog.ps1'
$toolsScript = Join-Path $PSScriptRoot 'PortableTools.ps1'
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.WinGetRuns.psm1')
if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }

function Get-DesktopRun {
    $file = Get-BarqLatestWinGetRun $DataRoot
    if (!$file) { return @{ status = ''; run = $null; retryIds = @() } }
    try { $run = Read-BarqWinGetRun $file.FullName $catalog.id }
    catch { return @{ status = 'WingetRunUnreadable'; run = $null; retryIds = @() } }
    $status = switch ($run.status) {
        'Queued' { if (Test-BarqWinGetRunStarting $file.LastWriteTimeUtc) { 'WingetRunRunning' } else { 'WingetRunIncomplete' } }
        'Running' { if (Test-BarqWinGetRunActive $run) { 'WingetRunRunning' } else { 'WingetRunIncomplete' } }
        'Completed' { if (@($run.rows | Where-Object outcome -In 'Pending','Working').Count) { 'WingetRunIncomplete' } else { 'WingetRunCompleted' } }
        'Cancelled' { 'WingetRunCancelled' }
        'Blocked' { 'WingetRunBlocked' }
    }
    return @{
        status = $status
        run = @{ id = $run.id; action = $run.action; rows = @($run.rows) }
        previous = $run
        retryIds = @((Get-BarqWinGetRetryRows $run) | ForEach-Object id)
    }
}

function Start-DesktopRun {
    $folder = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'WinGetRuns')).FullName
    $startLock = [IO.File]::Open((Join-Path $folder 'DesktopLaunch.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $current = Get-DesktopRun
        if ($current.status -eq 'WingetRunRunning') { throw 'A WinGet run is already active.' }
        # That lock is shared with the existing worker, including the WPF entry point.
        $workerLock = [IO.File]::Open((Join-Path $folder 'Operation.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        $workerLock.Dispose()
        $targets = @($Selection.Split(','))
        $previous = $null
        if ($Operation -ceq 'Retry') {
            if ($current.run.id -cne $RunId -or @($targets | Where-Object { $_ -cnotin $current.retryIds }).Count) {
                throw 'The selected run changed. Review its current results.'
            }
            $previous = $current.previous
            $action = $previous.action
        } else { $action = $Operation }
        if ($action -cnotin 'Check','Install','Uninstall','InstallBatch' -or
            ($action -ne 'InstallBatch' -and $targets.Count -ne 1) -or
            @($targets | Where-Object { $_ -cnotin $catalog.id }).Count -or
            @($targets | Sort-Object -Unique).Count -ne $targets.Count) { throw 'Invalid catalog selection.' }
        $receipt = New-BarqWinGetRun $DataRoot $action $targets $previous
        $shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        $packageArgument = if ($action -eq 'InstallBatch') { '-BatchIds' } else { '-Id' }
        $arguments = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "{0}" -Action {1} {2} "{3}" -ReceiptPath "{4}"' -f `
            $catalogScript,$action,$packageArgument,($targets -join ','),$receipt
        try { Start-Process -FilePath $shell -ArgumentList $arguments -WorkingDirectory ([Environment]::SystemDirectory) }
        catch {
            $run = Read-BarqWinGetRun $receipt $catalog.id
            if ($run.status -ceq 'Queued') { $run.status = 'Blocked'; Save-BarqWinGetRun $receipt $run }
            return @{ started=$false; file=[IO.Path]::GetFileName($receipt); action=$action; targets=$targets }
        }
        return @{ started=$true; file=[IO.Path]::GetFileName($receipt); action=$action; targets=$targets }
    } finally { $startLock.Dispose() }
}

$catalog = @(& $catalogScript -Action Catalog)
$result = switch ($CommandName) {
    'Catalog' {
        foreach ($app in $catalog) {
            $icon = Join-Path $PSScriptRoot ('ui\app-icons\{0}.png' -f $app.id)
            $app | Add-Member -NotePropertyName hasIcon -NotePropertyValue ([IO.File]::Exists($icon))
        }
        @{ apps = $catalog; tools = @(& $toolsScript -Action Catalog) }
    }
    'Readiness' { & $catalogScript -Action Readiness }
    'RunStatus' {
        $current = Get-DesktopRun
        $current.Remove('previous')
        # A link change only invalidates the previous probe. WinGet decides readiness.
        try { $current.networkAvailable = [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable() }
        catch { $current.networkAvailable = $null }
        $current
    }
    'ReadList' { @{ apps = @(& $catalogScript -Action ReadList -ListPath $Path) } }
    'SaveList' { & $catalogScript -Action SaveList -BatchIds $Selection -ListPath $Path; @{ saved = $true } }
    'StartRun' { Start-DesktopRun }
    'UpgradeAll' {
        if ((Get-DesktopRun).status -eq 'WingetRunRunning') { throw 'A WinGet run is already active.' }
        $shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        Start-Process -FilePath $shell -WorkingDirectory ([Environment]::SystemDirectory) -ArgumentList (
            '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "{0}" -Action UpgradeAll' -f $catalogScript)
        @{ started=$true }
    }
    'Tool' {
        if ($Operation -cnotin 'Run','Verify','OpenPage','OpenGuide') { throw 'Invalid tool action.' }
        $arguments = @{ Action=$Operation; Id=$Selection }
        if ($Path) { $arguments.Path = $Path }
        & $toolsScript @arguments
    }
}
ConvertTo-Json -InputObject $result -Depth 8 -Compress

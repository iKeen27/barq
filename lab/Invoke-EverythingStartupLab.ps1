#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet('Start','Logon')][string]$Stage='Start',[switch]$HyperVGuest)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')
$guest = Get-BarqStartupAppGuest -HyperVGuest:$HyperVGuest
$sid = $guest.sid
$root = $guest.root
$results = $guest.results
$before = Join-Path $results 'before-restart.json'
$after = Join-Path $results 'after-restore.json'
$end = Join-Path $results 'restored-app.json'
$checkpoint = Join-Path $root 'Checkpoint.txt'
$extract = Join-Path $root 'Extracted'
$app = Join-Path $root 'App\Everything.exe'
$runKey = 'Software\Microsoft\Windows\CurrentVersion\Run'
$failed = Join-Path $results "failure-$Stage.json"
$os = Get-CimInstance Win32_OperatingSystem
$boot = $os.LastBootUpTime.ToUniversalTime().ToString('o')
$edition = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name EditionID).EditionID

function Write-Evidence([string]$Path,$Value) {
    $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::WriteAllText($tmp,($Value | ConvertTo-Json -Depth 4))
    [IO.File]::Move($tmp,$Path)
}
function Assert-Status($Value,[string]$Expected) {
    if ($Value.status -ne $Expected) { throw "Expected $Expected. Observed $($Value.status)." }
}
function Test-AppRunning {
    foreach ($process in @(Get-Process Everything -ErrorAction SilentlyContinue)) {
        try { if ($process.Path -ieq $app) { return $true } } catch {} finally { $process.Dispose() }
    }
    return $false
}

try {
    if ($Stage -eq 'Start') {
        if ([IO.File]::Exists($before)) { return }
        if ([IO.Directory]::Exists($root)) { throw 'The application lab requires a fresh guest.' }
        if ($HyperVGuest -and @(Get-NetAdapter | Where-Object Status -eq 'Up').Count) {
            throw 'Disconnect the disposable guest from the network before running qualification.'
        }
        $existing = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$false)
        if ($existing) {
            try { if ('Everything' -in $existing.GetValueNames()) { throw 'The application lab requires a clean Startup entry.' } }
            finally { $existing.Dispose() }
        }
        $null = [IO.Directory]::CreateDirectory($extract)
        $null = [IO.Directory]::CreateDirectory($results)
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($app))
        $control = Join-Path $extract 'EverythingStartupControl.ps1'
        [IO.File]::Copy((Join-Path $PSScriptRoot 'EverythingStartupControl.ps1'),$control,$false)
        [IO.File]::Copy((Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1'),(Join-Path $extract 'StartupAppGuestGuard.ps1'),$false)
        [IO.File]::Copy((Join-Path $PSScriptRoot 'Everything.exe'),$app,$false)
        if ((Get-FileHash -LiteralPath $app).Hash -cne '4C994DA9C376CE264FB4F0B8A46D76ABAD3CE160D0CB8AA85883867EBC725FD4') {
            throw 'Everything executable digest mismatch.'
        }
        $config = Join-Path ([IO.Path]::GetDirectoryName($app)) 'Everything.ini'
        [IO.File]::WriteAllText($config,"[Everything]`r`nrun_as_admin=0`r`ncheck_for_updates=0`r`n")
        $seed = Start-Process -FilePath $app -ArgumentList '-install-current-user-run-on-system-startup' -WindowStyle Hidden -PassThru
        try { if (!$seed.WaitForExit(12000)) { throw 'Everything startup registration timed out.' } }
        finally { $seed.Dispose() }
        $observed = & $control -Action Inspect -HyperVGuest:$HyperVGuest
        if ($observed.status -ne 'EligibleForLab') {
            $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$false)
            if ($key) {
                try {
                    foreach ($name in @($key.GetValueNames() | Where-Object { $_ -like '*Everything*' })) {
                        Write-Warning ("Guest Run entry {0} ({1}): {2}" -f $name,$key.GetValueKind($name),$key.GetValue($name))
                    }
                } finally { $key.Dispose() }
            }
        }
        Assert-Status $observed 'EligibleForLab'
        $plan = & $control -Action Preview -HyperVGuest:$HyperVGuest
        Assert-Status $plan 'PreviewSaved'

        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$true)
        try {
            $original = $key.GetValue('Everything',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $kind = $key.GetValueKind('Everything')
            $sentinel = '"' + (Join-Path ([Environment]::SystemDirectory) 'cmd.exe') + '"'
            $key.SetValue('Everything',$sentinel,[Microsoft.Win32.RegistryValueKind]::String)
            Assert-Status (& $control -Action Inspect -HyperVGuest:$HyperVGuest) 'ReportOnly'
            Assert-Status (& $control -Action Apply -Id $plan.id -HyperVGuest:$HyperVGuest -Confirm:$false) 'ChangedSincePreview'
            if ($key.GetValue('Everything') -cne $sentinel) { throw 'Changed target was overwritten.' }
            $key.SetValue('Everything',$original,$kind)
            $key.Flush()
        } finally { $key.Dispose() }
        Assert-Status (& $control -Action Apply -Id $plan.id -HyperVGuest:$HyperVGuest -Confirm:$false) 'DisableVerified'
        Assert-Status (& $control -Action Inspect -HyperVGuest:$HyperVGuest) 'Absent'
        [IO.File]::WriteAllText($checkpoint,$plan.id)
        $moved = [IO.Path]::GetFullPath((Join-Path $root 'Extracted moved away'))
        $prefix = [IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
        if (![IO.Path]::GetFullPath($extract).StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
            !$moved.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw 'Unexpected guest paths.' }
        [IO.Directory]::Move($extract,$moved)
        $watcher = Join-Path $root 'Invoke-EverythingStartupLab.ps1'
        [IO.File]::Copy($PSCommandPath,$watcher,$false)
        [IO.File]::Copy((Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1'),(Join-Path $root 'StartupAppGuestGuard.ps1'),$false)
        $ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $watcher + '" -Stage Logon'
        if ($HyperVGuest) { $arguments += ' -HyperVGuest' }
        $action = New-ScheduledTaskAction -Execute $ps -Argument $arguments
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $sid
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
        $settings = New-ScheduledTaskSettingsSet -DisallowDemandStart
        $null = Register-ScheduledTask -TaskName 'BarqStartupAppLabObserver' -Action $action -Trigger $trigger -Principal $principal -Settings $settings
        Write-Evidence $before @{
            stage='DisableVerified'; bootUtc=$boot; edition=$edition; build=$os.BuildNumber
            nativeStartupOption=$true; changedTargetRejected=$true; protectedTargetReportOnly=$true
            extractedFolderMoved=$true
        }
        Restart-Computer
        return
    }
    if ([IO.File]::Exists($end)) { return }
    if ([IO.Directory]::Exists($extract)) { throw 'The extracted Barq location must be absent.' }
    $id = [IO.File]::ReadAllText($checkpoint)
    if ($id -cnotmatch '^[a-f0-9]{32}$') { throw 'Invalid recovery identifier.' }
    $originalBoot = [IO.File]::ReadAllText($before) | ConvertFrom-Json
    if ($originalBoot.bootUtc -eq $boot) { return }
    $safeControl = Join-Path (Join-Path (Join-Path $root 'Recovery') $id) 'EverythingStartupControl.ps1'
    if (![IO.File]::Exists($after)) {
        Assert-Status (& $safeControl -Action Inspect -HyperVGuest:$HyperVGuest) 'Absent'
        if (Test-AppRunning) { throw 'The disabled app started.' }
        Assert-Status (& $safeControl -Action Restore -Id $id -HyperVGuest:$HyperVGuest -Confirm:$false) 'RestoreVerified'
        Assert-Status (& $safeControl -Action Restore -Id $id -HyperVGuest:$HyperVGuest -Confirm:$false) 'OriginalAlreadyPresent'
        Write-Evidence $after @{stage='RestoreVerified'; bootUtc=$boot; durableRecoveryUsed=$true; appAbsentWhileDisabled=$true}
        Restart-Computer
        return
    }
    $last = [IO.File]::ReadAllText($after) | ConvertFrom-Json
    if ($last.bootUtc -eq $boot) { return }
    $deadline = [datetime]::UtcNow.AddSeconds(70)
    while (!(Test-AppRunning) -and [datetime]::UtcNow -lt $deadline) { Start-Sleep -Seconds 1 }
    if (!(Test-AppRunning)) { throw 'Everything did not launch after restart.' }
    Write-Evidence $end @{stage='RestoredAppObserved'; bootUtc=$boot; application='Everything 1.5.0.1424b'; observed=$true}
} catch {
    if (![IO.File]::Exists($failed)) { Write-Evidence $failed @{stage=$Stage; error=$_.Exception.Message; location=$_.ScriptStackTrace} }
    throw
}

$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$root = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('winget-run-' + [guid]::NewGuid().ToString('N')))).FullName
$testLib = [IO.Directory]::CreateDirectory((Join-Path $root 'lib')).FullName
Copy-Item -LiteralPath (Join-Path $package 'lib\Barq.WinGetRuns.psm1') -Destination $testLib
Import-Module (Join-Path $testLib 'Barq.WinGetRuns.psm1')
$entry = Join-Path $root 'WingetCatalog.ps1'
$body = [IO.File]::ReadAllText((Join-Path $package 'WingetCatalog.ps1'))
$start = $body.IndexOf('function Assert-BarqWinGetSource {')
$end = if ($start -ge 0) { $body.IndexOf('function Read-BarqInstalledState(',$start) } else { -1 }
if ($start -lt 0 -or $end -le $start) { throw 'Cannot isolate WinGet source and package operations.' }
$mock = @'
# One by one installs only. The administrator batch is tested below and, for real, on the CI runner.
if (!$testBatch) { $accountInstalls = @($catalog.id) }
function Assert-BarqWinGetSource {}
function Invoke-BarqCatalogCommand([string[]]$Arguments) {
    $idAt = [Array]::IndexOf($Arguments,'--id')
    if ($idAt -lt 0 -or '--exact' -cnotin $Arguments -or 'winget' -cnotin $Arguments) { throw 'Unbound package request.' }
    $packageId = $Arguments[$idAt+1]
    if ($Arguments[0] -eq 'list') {
        switch ($state[$packageId]) {
            'Installed' { return 0 }
            'Absent' { return -1978335212 }
            default { return 1 }
        }
    }
    if ($Arguments[0] -eq 'install' -and (('--silent' -cin $Arguments) -ne ($Action -ceq 'InstallBatch') -or
        ('--interactive' -cin $Arguments) -eq ($Action -ceq 'InstallBatch') -or
        ('--accept-package-agreements' -cin $Arguments) -ne ($Action -ceq 'InstallBatch'))) { throw 'Wrong installer mode.' }
    $mutations.Add("$($Arguments[0]):$packageId")
    $code = if ($codes.ContainsKey($packageId)) { $codes[$packageId] } else {0}
    if ($code -eq 0) {
        $state[$packageId] = if ($Arguments[0] -eq 'uninstall') {'Absent'} else {'Installed'}
    }
    return $code
}
'@
[IO.File]::WriteAllText($entry,($body.Substring(0,$start) + $mock + [Environment]::NewLine + $body.Substring($end)))
$catalogIds = @(& $entry -Action Catalog | ForEach-Object id)
$ids = @('7zip.7zip','Notepad++.Notepad++','VideoLAN.VLC','Google.Chrome')
$state = @{}
foreach ($id in $ids) { $state[$id] = 'Absent' }
$codes = @{'Notepad++.Notepad++'=2; 'VideoLAN.VLC'=-1978334964}
$mutations = [Collections.Generic.List[string]]::new()

$first = New-BarqWinGetRun $root InstallBatch $ids $null
$null = & $entry -Action InstallBatch -BatchIds ($ids -join ',') -ReceiptPath $first
$run = Read-BarqWinGetRun $first $catalogIds
if ($run.status -cne 'Cancelled' -or ($run.rows.outcome -join ',') -cne 'Verified,Failed,Cancelled,Pending' -or
    $run.rows[0].installed -cne 'Installed' -or $run.rows[1].operationCode -ne 2 -or $run.rows[1].listCode -ne -1978335212) {
    throw 'Mixed outcomes, native codes or the pending app were lost.'
}

$retryIds = @(Get-BarqWinGetRetryRows $run | ForEach-Object id)
$retry = New-BarqWinGetRun $root InstallBatch $retryIds $run
$state['Notepad++.Notepad++'] = 'Installed'
$state['VideoLAN.VLC'] = 'Unknown'
$codes.Clear()
$mutations.Clear()
$null = & $entry -Action InstallBatch -BatchIds ($retryIds -join ',') -ReceiptPath $retry
$result = Read-BarqWinGetRun $retry $catalogIds
if (($result.rows.outcome -join ',') -cne 'Verified,AlreadySatisfied,Unknown,Verified' -or
    ($mutations -join ',') -cne 'install:Google.Chrome' -or
    (Get-BarqLatestWinGetRun $root).FullName -ine $retry) {
    throw 'Retry did not preserve the earlier results or recheck each pending app.'
}

# Refusing the one administrator question cancels its apps, installs nothing and still leaves them for a retry.
$refused = Join-Path $root 'WingetRefused.ps1'
$text = [IO.File]::ReadAllText($entry)
$name = 'function Start-BarqElevatedInstall('
if (!$text.Contains($name)) { throw 'Cannot isolate the elevated install.' }
[IO.File]::WriteAllText($refused,$text.Replace($name,"function Start-BarqElevatedInstall([string[]]`$Ids) { throw [InvalidOperationException]'Refused' }`nfunction Start-Unused("))
$testBatch = $true
foreach ($id in $ids) { $state[$id] = 'Absent' }
$mutations.Clear()
$batch = New-BarqWinGetRun $root InstallBatch $ids $null
$null = & $refused -Action InstallBatch -BatchIds ($ids -join ',') -ReceiptPath $batch
$answer = Read-BarqWinGetRun $batch $catalogIds
if ($answer.status -cne 'Cancelled' -or ($answer.rows.outcome -join ',') -cne 'Cancelled,Cancelled,Cancelled,Cancelled' -or $mutations.Count -or
    @(Get-BarqWinGetRetryRows $answer).Count -ne 4) { throw 'A refused approval changed something or lost the list.' }
$testBatch = $false

$restart = New-BarqWinGetRun $root Install @('Valve.Steam') $null
$state['Valve.Steam'] = 'Absent'
$codes['Valve.Steam'] = -1978334967
$null = & $entry -Action Install -Id 'Valve.Steam' -ReceiptPath $restart
$rebootRun = Read-BarqWinGetRun $restart $catalogIds
if ($rebootRun.rows[0].outcome -cne 'RestartRequired' -or @(Get-BarqWinGetRetryRows $rebootRun).Count) {
    throw 'The restart requirement was treated as success or immediately retried.'
}

if (!(Test-BarqWinGetRunStarting ([DateTime]::UtcNow.AddSeconds(-60))) -or
    (Test-BarqWinGetRunStarting ([DateTime]::UtcNow.AddSeconds(-180)))) { throw 'A slow worker start was misreported.' }

$closed = New-BarqWinGetRun $root InstallBatch $ids $null
$incomplete = Read-BarqWinGetRun $closed $catalogIds
$incomplete.status = 'Running'
$incomplete.workerId = [int]::MaxValue
$incomplete.workerStarted = [DateTime]::UtcNow.Ticks
$incomplete.rows[0].outcome = 'Verified'
$incomplete.rows[1].outcome = 'Working'
Save-BarqWinGetRun $closed $incomplete
$reopened = Read-BarqWinGetRun $closed $catalogIds
if ((Test-BarqWinGetRunActive $reopened) -or $reopened.rows[0].outcome -cne 'Verified' -or
    @(Get-BarqWinGetRetryRows $reopened).Count -ne 3) { throw 'An interrupted run lost its completed rows or appeared active.' }

$mismatch = New-BarqWinGetRun $root Install @('Discord.Discord') $null
$mutationCount = $mutations.Count
$rejected = $false
try { $null = & $entry -Action Install -Id 'Mozilla.Firefox' -ReceiptPath $mismatch }
catch { $rejected = $true }
if (!$rejected -or $mutations.Count -ne $mutationCount) { throw 'A run accepted an unrelated app request.' }

[pscustomobject]@{fixture='Verified'; mixedOutcomes=$true; retryRecheck=$true; rebootPending=$true
    closedConsole=$true; exactRunBinding=$true; nativeWinGetInvoked=$false}

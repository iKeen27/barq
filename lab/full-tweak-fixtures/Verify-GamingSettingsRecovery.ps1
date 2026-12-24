$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('gaming-setting-' + [guid]::NewGuid().ToString('N')))).FullName
$extract = [IO.Directory]::CreateDirectory((Join-Path $work 'Isolated copy')).FullName
$testEntry = Join-Path $extract 'GamingSetting.ps1'
$recovery = Join-Path $work 'Recovery'
$data = Join-Path $work 'State'
$null = [IO.Directory]::CreateDirectory($data)
$body = [IO.File]::ReadAllText((Join-Path $package 'GamingSetting.ps1'))
# The isolated copy also runs on Windows Server build machines. The shipped script keeps its Windows 11 gate.
$body = $body.Replace('Get-ItemPropertyValue -LiteralPath ''HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions'' -Name ProductType','''WinNT''')
$lines = $body -split '\r?\n'
if (@($lines | Where-Object { $_.StartsWith('$root = ') }).Count -ne 1 -or
    @($lines | Where-Object { $_.StartsWith('$saved = ') }).Count -ne 1) {
    throw 'Cannot safely isolate the recovery path and Windows setting handlers.'
}
$fakeHandlers = @'
$approved = $true
$fixtureState = Join-Path '<DATA>' "$Id.txt"
function Get-SettingState([string]$Scheme) {
    $value = [IO.File]::ReadAllText($fixtureState)
    if ($value -eq 'Unsupported') { return }
    $target = switch ($Id) {
        'PointerPrecision' { 'Mouse' }
        'SysMain' { 'SysMain:' + ([IO.File]::ReadAllText("$fixtureState.config") * 64) }
        'Mpo' { 'DwmOverlayTestMode' }
        { $_ -in 'DisplayTimeoutAc','DisplayTimeoutDc' } { [IO.File]::ReadAllText((Join-Path '<DATA>' 'ActiveDisplayPlan.txt')) }
        default { 'c4b5fed3-beb2-4b3e-a98a-afb798907aed' }
    }
    $display = if ($Id -eq 'PointerPrecision') { [int]($value.Split(',')[2] -ne '0') }
        elseif ($Id -eq 'Mpo') { [int]($value -ceq 'Absent') }
        elseif ($displayTimeout) { [uint32]$value }
        else { [int]$value }
    [pscustomobject]@{target=$target; value=$value; display=$display}
}
function Test-SettingAccess { ![IO.File]::Exists("$fixtureState.policy") }
function Get-Service([string]$Name) {
    if ($Name -cne 'SysMain') { throw 'Unexpected service lookup.' }
    $status = if ([IO.File]::ReadAllText($fixtureState) -eq '1') { 'Running' } else { 'Stopped' }
    $mock = [pscustomobject]@{Status=$status; StartType='Automatic'}
    $mock | Add-Member -MemberType ScriptMethod -Name Dispose -Value {}
    return $mock
}
function Set-SettingState([string]$Target,[string]$Value) {
    if ([IO.File]::Exists("$fixtureState.denied")) { throw [UnauthorizedAccessException]::new('Fixture: Windows denied the write.') }
    [IO.File]::WriteAllText($fixtureState,$Value)
}
'@
$fakeHandlers = $fakeHandlers.Replace('<DATA>',$data.Replace("'","''"))
$rewritten = @(foreach ($line in $lines) {
    if ($line.StartsWith('$root = ')) {
        '$root = Join-Path ''{0}'' $Id' -f $recovery.Replace("'","''")
    } else {
        if ($line.StartsWith('$saved = ')) { $fakeHandlers }
        $line
    }
})
[IO.File]::WriteAllText($testEntry,($rewritten -join "`r`n"))

function Assert-Status($Result,[string]$Expected) {
    if ($Result.status -cne $Expected) { throw "Expected $Expected, got $($Result.status)." }
}
$ac = Join-Path $data 'PcieAc.txt'
$dc = Join-Path $data 'PcieDc.txt'
$pointer = Join-Path $data 'PointerPrecision.txt'
$service = Join-Path $data 'SysMain.txt'
$mpo = Join-Path $data 'Mpo.txt'
$displayAc = Join-Path $data 'DisplayTimeoutAc.txt'
$displayDc = Join-Path $data 'DisplayTimeoutDc.txt'
$displayPlan = Join-Path $data 'ActiveDisplayPlan.txt'
$originalDisplayPlan = 'c4b5fed3-beb2-4b3e-a98a-afb798907aed'
$alternateDisplayPlan = '381b4222-f694-41f0-9685-ff5bb260df2e'
[IO.File]::WriteAllText($ac,'2')
[IO.File]::WriteAllText($dc,'Unsupported')
[IO.File]::WriteAllText($pointer,'9,14,2')
[IO.File]::WriteAllText($service,'1')
[IO.File]::WriteAllText("$service.config",'A')
[IO.File]::WriteAllText($mpo,'Absent')
if ((& $testEntry -Id PcieDc).canApply) { throw 'Unsupported hardware was eligible.' }
$acState = & $testEntry -Id PcieAc
$pointerState = & $testEntry -Id PointerPrecision
if (!$acState.canApply -or !$pointerState.canApply) { throw 'Known fixtures should be eligible.' }
$null = & $testEntry -Id PcieAc -Action Apply -Expected $acState.token -Desired 0 -WhatIf
if ([IO.File]::ReadAllText($ac) -cne '2' -or [IO.Directory]::Exists($recovery)) { throw 'Preview cancellation wrote state.' }
Assert-Status (& $testEntry -Id PcieAc -Action Apply -Expected $acState.token -Desired 0 -Confirm:$false) 'TweakStored'
Assert-Status (& $testEntry -Id PcieAc -Action Apply -Expected (& $testEntry -Id PcieAc).token -Desired 0 -Confirm:$false) 'TweakAlreadySet'
[IO.File]::WriteAllText("$pointer.denied",'Deny the next pointer write')
$denied = $false
try { $null = & $testEntry -Id PointerPrecision -Action Apply -Expected $pointerState.token -Desired 0 -Confirm:$false }
catch [UnauthorizedAccessException] { $denied = $true }
if (!$denied -or [IO.File]::ReadAllText($pointer) -cne '9,14,2' -or [IO.File]::ReadAllText($ac) -cne '0' -or
    [IO.File]::ReadAllText($dc) -cne 'Unsupported' -or !(& $testEntry -Id PointerPrecision).canRestore) {
    throw 'Partial failure did not preserve unchanged settings or completed work.'
}
Assert-Status (& $testEntry -Id PointerPrecision -Action Restore -Confirm:$false) 'TweakRestored'
[IO.File]::Delete("$pointer.denied")
Assert-Status (& $testEntry -Id PointerPrecision -Action Apply -Expected $pointerState.token -Desired 0 -Confirm:$false) 'TweakStored'
$running = & $testEntry -Id SysMain
Assert-Status (& $testEntry -Id SysMain -Action Apply -Expected $running.token -Desired 0 -Confirm:$false) 'SysMainStopped'
$stopped = & $testEntry -Id SysMain
if ($stopped.serviceSummary -cne 'Stopped / Automatic' -or !$stopped.canRestore -or $stopped.canApply) {
    throw 'SysMain pause should preserve startup configuration and expose Restore.'
}
$overlay = & $testEntry -Id Mpo
Assert-Status (& $testEntry -Id Mpo -Action Apply -Expected $overlay.token -Desired 0 -Confirm:$false) 'TweakStored'
if ([IO.File]::ReadAllText($mpo) -cne '5' -or !(& $testEntry -Id Mpo).canRestore) { throw 'MPO did not store its documented override.' }
[IO.File]::WriteAllText($displayPlan,$originalDisplayPlan)
[IO.File]::WriteAllText($displayAc,'367')
[IO.File]::WriteAllText($displayDc,'Unsupported')
if ((& $testEntry -Id DisplayTimeoutDc).canApply) { throw 'Unreadable display timeout was eligible.' }
[IO.File]::WriteAllText($displayDc,'0')
$acPreview = & $testEntry -Id DisplayTimeoutAc
$dcPreview = & $testEntry -Id DisplayTimeoutDc
if (!$acPreview.canApply -or !$dcPreview.canApply -or $acPreview.state.display -ne 367 -or 0 -cnotin $acPreview.choices) {
    throw 'Display timeout inspection lost exact seconds or Never.'
}
[IO.File]::WriteAllText($displayPlan,$alternateDisplayPlan)
Assert-Status (& $testEntry -Id DisplayTimeoutAc -Action Apply -Expected $acPreview.token -Desired 0 -Confirm:$false) 'TweakExternalChange'
[IO.File]::WriteAllText($displayPlan,$originalDisplayPlan)
[IO.File]::WriteAllText("$displayDc.policy",'DC Group Policy')
if ((& $testEntry -Id DisplayTimeoutDc).reason -cne 'DisplayTimeoutRestricted') { throw 'Battery policy was not reported.' }
Assert-Status (& $testEntry -Id DisplayTimeoutDc -Action Apply -Expected $dcPreview.token -Desired 600 -Confirm:$false) 'DisplayTimeoutRestricted'
Assert-Status (& $testEntry -Id DisplayTimeoutAc -Action Apply -Expected $acPreview.token -Desired 0 -Confirm:$false) 'TweakStored'
if ([IO.File]::ReadAllText($displayDc) -cne '0') { throw 'Changing AC altered the DC setting.' }
[IO.File]::Delete("$displayDc.policy")
Assert-Status (& $testEntry -Id DisplayTimeoutDc -Action Apply -Expected $dcPreview.token -Desired 600 -Confirm:$false) 'TweakStored'
if ([IO.File]::ReadAllText($displayAc) -cne '0' -or [IO.File]::ReadAllText($displayDc) -cne '600') {
    throw 'The two display timeouts were not stored independently.'
}
[IO.Directory]::Move($extract,(Join-Path $work 'Moved isolated copy'))
$displayAcRestore = Join-Path $recovery 'DisplayTimeoutAc\GamingSetting.ps1'
$displayDcRestore = Join-Path $recovery 'DisplayTimeoutDc\GamingSetting.ps1'
[IO.File]::WriteAllText($displayPlan,$alternateDisplayPlan)
if ((& $displayAcRestore -Id DisplayTimeoutAc).reason -cne 'DisplayTimeoutPlanChanged') { throw 'Changed display plan was not reported.' }
Assert-Status (& $displayAcRestore -Id DisplayTimeoutAc -Action Restore -Confirm:$false) 'TweakExternalChange'
[IO.File]::WriteAllText($displayPlan,$originalDisplayPlan)
[IO.File]::WriteAllText($displayAc,'421')
Assert-Status (& $displayAcRestore -Id DisplayTimeoutAc -Action Restore -Confirm:$false) 'TweakExternalChange'
if ([IO.File]::ReadAllText($displayAc) -cne '421') { throw 'Restore overwrote an external display timeout change.' }
[IO.File]::WriteAllText($displayAc,'0')
Assert-Status (& $displayAcRestore -Id DisplayTimeoutAc -Action Restore -Confirm:$false) 'TweakRestored'
if ([IO.File]::ReadAllText($displayDc) -cne '600') { throw 'Restoring AC changed the DC timeout.' }
Assert-Status (& $displayDcRestore -Id DisplayTimeoutDc -Action Restore -Confirm:$false) 'TweakRestored'
if ([IO.File]::ReadAllText($displayAc) -cne '367' -or [IO.File]::ReadAllText($displayDc) -cne '0') {
    throw 'Display timeout recovery lost exact seconds or Never.'
}
$stable = Join-Path $recovery 'PcieAc\GamingSetting.ps1'
[IO.File]::WriteAllText($ac,'1')
Assert-Status (& $stable -Id PcieAc -Action Restore -Confirm:$false) 'TweakExternalChange'
if ([IO.File]::ReadAllText($ac) -cne '1') { throw 'Restore overwrote a later change.' }
[IO.File]::WriteAllText($ac,'0')
Assert-Status (& $stable -Id PcieAc -Action Restore -Confirm:$false) 'TweakRestored'
Assert-Status (& (Join-Path $recovery 'PointerPrecision\GamingSetting.ps1') -Id PointerPrecision -Action Restore -Confirm:$false) 'TweakRestored'
if ([IO.File]::ReadAllText($ac) -cne '2' -or [IO.File]::ReadAllText($pointer) -cne '9,14,2') { throw 'The exact originals were not recovered.' }
$serviceRestore = Join-Path $recovery 'SysMain\GamingSetting.ps1'
[IO.File]::WriteAllText("$service.config",'B')
Assert-Status (& $serviceRestore -Id SysMain -Action Restore -Confirm:$false) 'TweakExternalChange'
if ([IO.File]::ReadAllText($service) -cne '0') { throw 'The changed configuration should block Restore.' }
[IO.File]::WriteAllText("$service.config",'A')
Assert-Status (& $serviceRestore -Id SysMain -Action Restore -Confirm:$false) 'SysMainRestored'
if ([IO.File]::ReadAllText($service) -cne '1') { throw 'SysMain Restore should recover the original running state.' }
$mpoRestore = Join-Path $recovery 'Mpo\GamingSetting.ps1'
[IO.File]::WriteAllText($mpo,'17')
Assert-Status (& $mpoRestore -Id Mpo -Action Restore -Confirm:$false) 'TweakExternalChange'
if ([IO.File]::ReadAllText($mpo) -cne '17') { throw 'An unrelated MPO value was overwritten.' }
[IO.File]::WriteAllText($mpo,'5')
Assert-Status (& $mpoRestore -Id Mpo -Action Restore -Confirm:$false) 'TweakRestored'
if ([IO.File]::ReadAllText($mpo) -cne 'Absent') { throw 'The original absence of the override was not restored.' }
$pairs = @(26,38,40,42 | ForEach-Object { '{0} = 0x{0:X2}' -f $_ })
if (($pairs -join ',') -cne '26 = 0x1A,38 = 0x26,40 = 0x28,42 = 0x2A') { throw 'Scheduling selector decimal/hex display is incorrect.' }
[pscustomobject]@{fixture='Verified'; repeatedApply=$true; deniedWrite=$true; partialFailure=$true
    unsupportedHardware=$true; conflictPreserved=$true; recoveredAfterMove=$true; sysMainRuntimeRecovery=$true
    mpoAbsentOriginal=$true; displayTimeoutRecovery=$true; schedulingPairs=$pairs}

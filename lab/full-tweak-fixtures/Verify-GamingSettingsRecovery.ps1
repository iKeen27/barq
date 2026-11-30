$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('gaming-setting-' + [guid]::NewGuid().ToString('N')))).FullName
$extract = [IO.Directory]::CreateDirectory((Join-Path $work 'Isolated copy')).FullName
$testEntry = Join-Path $extract 'GamingSetting.ps1'
$recovery = Join-Path $work 'Recovery'
$data = Join-Path $work 'State'
$null = [IO.Directory]::CreateDirectory($data)
$body = [IO.File]::ReadAllText((Join-Path $package 'GamingSetting.ps1'))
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
    $target = if ($Id -eq 'PointerPrecision') { 'Mouse' } else { 'c4b5fed3-beb2-4b3e-a98a-afb798907aed' }
    $display = if ($Id -eq 'PointerPrecision') { [int]($value.Split(',')[2] -ne '0') } else { [int]$value }
    [pscustomobject]@{target=$target; value=$value; display=$display}
}
function Test-SettingAccess { $true }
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
[IO.File]::WriteAllText($ac,'2')
[IO.File]::WriteAllText($dc,'Unsupported')
[IO.File]::WriteAllText($pointer,'9,14,2')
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
[IO.Directory]::Move($extract,(Join-Path $work 'Moved isolated copy'))
$stable = Join-Path $recovery 'PcieAc\GamingSetting.ps1'
[IO.File]::WriteAllText($ac,'1')
Assert-Status (& $stable -Id PcieAc -Action Restore -Confirm:$false) 'TweakExternalChange'
if ([IO.File]::ReadAllText($ac) -cne '1') { throw 'Restore overwrote a later change.' }
[IO.File]::WriteAllText($ac,'0')
Assert-Status (& $stable -Id PcieAc -Action Restore -Confirm:$false) 'TweakRestored'
Assert-Status (& (Join-Path $recovery 'PointerPrecision\GamingSetting.ps1') -Id PointerPrecision -Action Restore -Confirm:$false) 'TweakRestored'
if ([IO.File]::ReadAllText($ac) -cne '2' -or [IO.File]::ReadAllText($pointer) -cne '9,14,2') { throw 'The exact originals were not recovered.' }
$pairs = @(26,38,40,42 | ForEach-Object { '{0} = 0x{0:X2}' -f $_ })
if (($pairs -join ',') -cne '26 = 0x1A,38 = 0x26,40 = 0x28,42 = 0x2A') { throw 'Scheduling selector decimal/hex display is incorrect.' }
[pscustomobject]@{fixture='Verified'; repeatedApply=$true; deniedWrite=$true; partialFailure=$true
    unsupportedHardware=$true; conflictPreserved=$true; recoveredAfterMove=$true; schedulingPairs=$pairs}

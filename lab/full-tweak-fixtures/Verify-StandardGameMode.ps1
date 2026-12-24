$ErrorActionPreference = 'Stop'
$entry = Join-Path (Split-Path $PSScriptRoot -Parent) 'GameMode.ps1'
$id = [guid]::NewGuid().ToString('N')
$fixture = "Software\BarqModeFixture-$id"
$work = Join-Path $PSScriptRoot "game-mode-standard-$id"
$package = [IO.Directory]::CreateDirectory((Join-Path $work 'Extracted')).FullName
$recovery = Join-Path $work 'Recovery'
$active = Join-Path $package 'GameMode.ps1'
$stable = Join-Path $recovery 'GameMode.ps1'
$body = [IO.File]::ReadAllText($entry)
$scopeLine = '$registryPath = ''Software\Microsoft\GameBar'''
$rootLine = '$stateRoot = Join-Path ([Environment]::GetFolderPath(''LocalApplicationData'')) ''Barq\GameModeRecovery'''
if (!$body.Contains($scopeLine) -or !$body.Contains($rootLine)) { throw 'The scope of the fixture could not be isolated.' }
$body = $body.Replace($scopeLine,('$registryPath = ''{0}''' -f $fixture)).Replace($rootLine,('$stateRoot = ''{0}''' -f $recovery))
if ($body.Contains($scopeLine) -or $body.Contains($rootLine)) { throw 'The fixture still refers to a real setting.' }
# The isolated copy also runs on Windows Server build machines. The shipped script keeps its Windows 11 gate.
$body = $body.Replace('Get-ItemPropertyValue -LiteralPath ''HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions'' -Name ProductType','''WinNT''')
[IO.File]::WriteAllText($active,$body)
$hive = [Microsoft.Win32.Registry]::CurrentUser
$key = $hive.CreateSubKey($fixture)
try {
    $dword = [Microsoft.Win32.RegistryValueKind]::DWord
    $name = 'AutoGameModeEnabled'
    $key.SetValue('AllowAutoGameMode',1,$dword)
    $missing = & $active
    if ($missing.state -cne 'Default' -or !$missing.canApply) { throw 'Absent original was not eligible.' }
    if ((& $active -Action Apply -Expected Default -Desired On -Confirm:$false).status -cne 'GameModeApplied' -or
        (& $active -Action Apply -Expected On -Desired On -Confirm:$false).status -cne 'GameModeApplied' -or
        $key.GetValue($name) -ne 1 -or ![IO.File]::Exists((Join-Path $recovery 'AbsentOriginal.bin'))) {
        throw 'Repeated Apply did not preserve On and the absent original.'
    }
    [IO.Directory]::Move($package,(Join-Path $work 'Moved extracted package'))
    if ((& $stable -Action Restore -Confirm:$false).status -cne 'GameModeRestored' -or $name -in $key.GetValueNames()) {
        throw 'Independent recovery did not restore the absent value.'
    }
    $key.SetValue($name,1,$dword)
    if ((& $stable -Action Apply -Expected Off -Confirm:$false).status -cne 'GameModeChanged' -or $key.GetValue($name) -ne 1) {
        throw 'Stale preview was accepted.'
    }
    if ((& $stable -Action Apply -Expected On -Desired Off -Confirm:$false).status -cne 'GameModeApplied' -or $key.GetValue($name) -ne 0 -or
        !(& $stable).canRestore) { throw 'Game Mode Off could not be applied.' }
    $key.SetValue($name,9,$dword)
    if ((& $stable -Action Restore -Confirm:$false).status -cne 'GameModeChanged' -or $key.GetValue($name) -ne 9) {
        throw 'An intervening unknown value was overwritten.'
    }
    $key.SetValue($name,0,$dword)
    if ((& $stable -Action Restore -Confirm:$false).status -cne 'GameModeRestored' -or $key.GetValue($name) -ne 1) {
        throw 'Independent recovery did not restore On.'
    }
    $key.SetValue($name,0,$dword)
    if ((& $stable -Action Apply -Expected Off -Confirm:$false).status -cne 'GameModeApplied' -or $key.GetValue($name) -ne 1 -or
        (& $stable -Action Restore -Confirm:$false).status -cne 'GameModeRestored' -or $key.GetValue($name) -ne 0 -or
        $key.GetValue('AllowAutoGameMode') -ne 1) { throw 'The explicit Off state or neighboring settings were not preserved.' }
    [pscustomobject]@{fixture='Verified'; explicitBothDirections=$true; repeatedOn=$true; absentOriginal=$true; recoveredAfterPackageMoved=$true; staleValuePreserved=$true}
} finally {
    $key.Dispose()
    $hive.DeleteSubKey($fixture)
}
$live = & $entry
if ($live.canApply) { $null = & $entry -Action Apply -Expected $live.state -WhatIf }
$after = & $entry
if ($after.state -cne $live.state -or $after.hasRecovery -ne $live.hasRecovery) { throw 'The live Game Mode setting changed.' }
[pscustomobject]@{liveState=$live.state; eligible=$live.canApply; liveWrite=$false}

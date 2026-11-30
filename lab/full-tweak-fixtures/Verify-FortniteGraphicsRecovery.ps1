$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$module = Join-Path $project 'lib\Barq.GpuPreference.psm1'
$entry = Join-Path $project 'FortniteGraphics.ps1'
Import-Module $module -Force
$hive = [Microsoft.Win32.Registry]::CurrentUser
$fixture = 'Software\BarqGpuFixture-' + [guid]::NewGuid().ToString('N')
$target = 'C:\BarqGpuFixture\FortniteClient-Win64-Shipping.exe'
$root = Join-Path $PSScriptRoot ('gpu-' + [guid]::NewGuid().ToString('N'))
$options = @{Hive=$hive; KeyPath=$fixture; RecoveryRoot=$root}
$key = $hive.CreateSubKey($fixture)
try {
    foreach ($case in 'Absent','Empty','Mixed') {
        $key.DeleteValue($target,$false)
        $key.SetValue('Another app','GpuPreference=1;',[Microsoft.Win32.RegistryValueKind]::String)
        if ($case -eq 'Empty') { $key.SetValue($target,'',[Microsoft.Win32.RegistryValueKind]::String) }
        if ($case -eq 'Mixed') { $key.SetValue($target,'AutoHDREnable=0;GpuPreference=1;SwapEffectUpgradeEnable=1;',[Microsoft.Win32.RegistryValueKind]::String) }
        $original = Read-BarqGpuPreference $hive $fixture $target
        if ((Invoke-BarqGpuPreference @options -Action Apply -Target $target -Expected ('A' * 64)) -ne 'GraphicsChanged' -or
            [IO.File]::Exists((Join-Path $root 'Original.bin'))) { throw 'Stale preview was accepted.' }
        if ((Invoke-BarqGpuPreference @options -Action Apply -Target $target -Expected $original.token -RecoveryFiles @($entry,$module)) -ne 'GraphicsApplied') {
            throw 'Apply failed.'
        }
        $applied = (Read-BarqGpuPreference $hive $fixture $target).raw
        $expected = if ($case -eq 'Mixed') {'AutoHDREnable=0;GpuPreference=2;SwapEffectUpgradeEnable=1;'} else {'GpuPreference=2;'}
        if ($applied -cne $expected) { throw 'Apply changed unrelated settings.' }
        $key.SetValue($target,'GpuPreference=0;',[Microsoft.Win32.RegistryValueKind]::String)
        if ((Invoke-BarqGpuPreference @options -Action Restore) -ne 'GraphicsChanged') { throw 'A conflicting change was overwritten.' }
        $key.SetValue($target,$applied,[Microsoft.Win32.RegistryValueKind]::String)
        Remove-Module Barq.GpuPreference
        Import-Module (Join-Path $root 'lib\Barq.GpuPreference.psm1') -Force
        if ((Invoke-BarqGpuPreference @options -Action Restore) -ne 'GraphicsRestored') { throw 'Recovery failed.' }
        $final = Read-BarqGpuPreference $hive $fixture $target
        if ($final.token -cne $original.token -or $key.GetValue('Another app') -cne 'GpuPreference=1;') {
            throw 'Exact restoration or neighboring value check failed.'
        }
        [pscustomobject]@{case=$case; apply='Verified'; independentRecovery='Verified'; conflictPreserved=$true}
        Remove-Module Barq.GpuPreference
        Import-Module $module -Force
    }
} finally {
    $key.Dispose()
    $hive.DeleteSubKey($fixture)
}
if ($hive.OpenSubKey($fixture)) { throw 'The test key was not cleaned up.' }

$live = & $entry
if ($live.canApply) {
    $null = & $entry -Action Apply -ExpectedPath $live.executable -ExpectedToken $live.stateToken -WhatIf
    $after = & $entry
    if ($after.stateToken -cne $live.stateToken -or $after.hasRecovery -ne $live.hasRecovery) {
        throw 'WhatIf changed the live preference.'
    }
}
[pscustomobject]@{livePreference=$live.preference; targetAvailable=$live.canApply; liveWrite=$false}

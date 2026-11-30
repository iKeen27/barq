$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$entry = Join-Path $project 'XboxStartup.ps1'
$module = Join-Path $project 'lib\Barq.XboxStartup.psm1'
$hive = [Microsoft.Win32.Registry]::CurrentUser
$fixture = 'Software\BarqXboxFixture-' + [guid]::NewGuid().ToString('N')
$root = Join-Path $PSScriptRoot ('xbox-' + [guid]::NewGuid().ToString('N'))
$options = @{Hive=$hive; KeyPath=$fixture; RecoveryRoot=$root}
Import-Module $module -Force
$key = $hive.CreateSubKey($fixture)
try {
    if ((Invoke-BarqXboxStartup @options -Action Disable) -cne 'XboxStartupChanged') { throw 'Missing State was accepted.' }
    foreach ($value in 0,1,3,4) {
        $key.SetValue('State',$value,[Microsoft.Win32.RegistryValueKind]::DWord)
        if ((Invoke-BarqXboxStartup @options -Action Disable) -cne 'XboxStartupChanged' -or $key.GetValue('State') -ne $value) {
            throw 'An ineligible State was changed.'
        }
    }
    $key.SetValue('State','2',[Microsoft.Win32.RegistryValueKind]::String)
    if ((Invoke-BarqXboxStartup @options -Action Disable) -cne 'XboxStartupChanged') { throw 'A non-DWORD state was accepted.' }
    $key.SetValue('State',2,[Microsoft.Win32.RegistryValueKind]::DWord)
    $key.SetValue('Marker','Preserve',[Microsoft.Win32.RegistryValueKind]::String)
    if ((Invoke-BarqXboxStartup @options -Action Disable -RecoveryFiles @($entry,$module)) -cne 'XboxStartupDisabled' -or
        $key.GetValue('State') -ne 1) { throw 'Disable failed.' }
    if ((Invoke-BarqXboxStartup @options -Action Disable) -cne 'XboxStartupRestoreFirst') { throw 'An active recovery was ignored.' }
    $key.SetValue('State',3,[Microsoft.Win32.RegistryValueKind]::DWord)
    if ((Invoke-BarqXboxStartup @options -Action Restore) -cne 'XboxStartupChanged' -or $key.GetValue('State') -ne 3) {
        throw 'Restore overwrote a policy state.'
    }
    $key.SetValue('State',1,[Microsoft.Win32.RegistryValueKind]::DWord)
    Remove-Module Barq.XboxStartup
    Import-Module (Join-Path $root 'lib\Barq.XboxStartup.psm1') -Force
    if ((Invoke-BarqXboxStartup @options -Action Restore) -cne 'XboxStartupRestored' -or $key.GetValue('State') -ne 2 -or
        $key.GetValueKind('State') -ne [Microsoft.Win32.RegistryValueKind]::DWord -or $key.GetValue('Marker') -cne 'Preserve' -or
        ![IO.File]::Exists((Join-Path $root 'XboxStartup.ps1'))) { throw 'Independent recovery was incomplete.' }
    [pscustomobject]@{fixture='Verified'; originalDword=2; disabledDword=1; restoredDword=$key.GetValue('State');
        independentRecovery=$true; policyConflictPreserved=$true; neighboringValuePreserved=$true}
} finally {
    $key.Dispose()
    $hive.DeleteSubKey($fixture)
}
if ($hive.OpenSubKey($fixture)) { throw 'The temporary fixture registry key remains.' }
$live = & $entry
$blocked = & $entry -Action Disable -ExpectedVersion '0.0.0.0' -Confirm:$false
$after = & $entry
if ($blocked.status -cne 'XboxStartupChanged' -or $after.state -cne $live.state -or $after.hasRecovery -ne $live.hasRecovery) {
    throw 'The production guard failed.'
}
[pscustomobject]@{liveState=$live.state; registered=$live.registered; canDisable=$live.canDisable; liveWrite=$false}

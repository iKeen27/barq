$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$entry = Join-Path $project 'BackgroundRecording.ps1'
$module = Join-Path $project 'lib\Barq.BackgroundRecording.psm1'
$hive = [Microsoft.Win32.Registry]::CurrentUser
$stem = 'Software\BarqCaptureFixture-' + [guid]::NewGuid().ToString('N')
$root = Join-Path $PSScriptRoot ('recording-' + [guid]::NewGuid().ToString('N'))
$options = @{UserHive=$hive; PolicyHive=$hive; PreferencePath="$stem-Preference"; GameRecordingPath="$stem-Global";
    PolicyPath="$stem-Policy"; RecoveryRoot=$root}
Import-Module $module -Force
$keys = @{}
try {
    foreach ($part in 'PreferencePath','GameRecordingPath','PolicyPath') { $keys[$part] = $hive.CreateSubKey($options[$part]) }
    $pref = $keys.PreferencePath
    $game = $keys.GameRecordingPath
    $policy = $keys.PolicyPath
    $kind = [Microsoft.Win32.RegistryValueKind]::DWord
    $game.SetValue('GameDVR_Enabled',1,$kind)
    $pref.SetValue('AppCaptureEnabled',1,$kind)
    if ((Invoke-BarqBackgroundRecording @options -Action Disable) -cne 'RecordingChanged') { throw 'Absent preference was changed.' }
    $pref.SetValue('HistoricalCaptureEnabled','1',[Microsoft.Win32.RegistryValueKind]::String)
    if ((Invoke-BarqBackgroundRecording @options -Action Disable) -cne 'RecordingChanged') { throw 'Non-DWORD preference was changed.' }
    $pref.SetValue('HistoricalCaptureEnabled',1,$kind)
    $policy.SetValue('AllowGameDVR',0,$kind)
    if ((Invoke-BarqBackgroundRecording @options -Action Disable) -cne 'RecordingChanged') { throw 'Policy disallow was ignored.' }
    $policy.SetValue('AllowGameDVR',1,$kind)
    if ((Invoke-BarqBackgroundRecording @options -Action Disable -RecoveryFiles @($entry,$module)) -cne 'RecordingDisabled' -or
        $pref.GetValue('HistoricalCaptureEnabled') -ne 0) { throw 'Disable failed.' }
    $game.SetValue('GameDVR_Enabled',0,$kind)
    if ((Invoke-BarqBackgroundRecording @options -Action Restore) -cne 'RecordingChanged') { throw 'Recording state conflict was ignored.' }
    $game.SetValue('GameDVR_Enabled',1,$kind)
    Remove-Module Barq.BackgroundRecording
    Import-Module (Join-Path $root 'lib\Barq.BackgroundRecording.psm1') -Force
    if ((Invoke-BarqBackgroundRecording @options -Action Restore) -cne 'RecordingRestored' -or
        $pref.GetValue('HistoricalCaptureEnabled') -ne 1 -or
        $pref.GetValueKind('HistoricalCaptureEnabled') -ne $kind -or
        $pref.GetValue('AppCaptureEnabled') -ne 1 -or $game.GetValue('GameDVR_Enabled') -ne 1 -or
        $policy.GetValue('AllowGameDVR') -ne 1 -or ![IO.File]::Exists((Join-Path $root 'BackgroundRecording.ps1'))) {
        throw 'Independent recovery or adjacent setting verification failed.'
    }
    [pscustomobject]@{fixture='Verified'; disabled=0; restored=1; independentRecovery=$true; neighboringSettingsPreserved=$true; policyBlockVerified=$true}
} finally {
    foreach ($part in $keys.Keys) {
        $keys[$part].Dispose()
        $hive.DeleteSubKey($options[$part])
    }
}
$live = & $entry
[pscustomobject]@{livePreference=$live.preference; gameRecording=$live.gameRecording; policy=$live.policy; canDisable=$live.canDisable; liveWrite=$false}

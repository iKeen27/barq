#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','Disable','Restore')][string]$Action='Inspect',
    [ValidateSet('On','Unconfigured')][string]$ExpectedGameRecording,
    [ValidateSet('On','Unconfigured')][string]$ExpectedPolicy
)

$ErrorActionPreference = 'Stop'
$module = Join-Path $PSScriptRoot 'lib\Barq.BackgroundRecording.psm1'
Import-Module $module
$operation = @{
    UserHive=[Microsoft.Win32.Registry]::CurrentUser
    PreferencePath='Software\Microsoft\Windows\CurrentVersion\GameDVR'
    GameRecordingPath='System\GameConfigStore'
    PolicyHive=[Microsoft.Win32.Registry]::LocalMachine
    PolicyPath='Software\Policies\Microsoft\Windows\GameDVR'
    RecoveryRoot=(Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\BackgroundRecordingRecovery')
    RecoveryFiles=@($PSCommandPath,$module)
}
$result = [ordered]@{
    preference=(Read-BarqCaptureFlag $operation.UserHive $operation.PreferencePath 'HistoricalCaptureEnabled')
    gameRecording=(Read-BarqCaptureFlag $operation.UserHive $operation.GameRecordingPath 'GameDVR_Enabled')
    policy=(Read-BarqCaptureFlag $operation.PolicyHive $operation.PolicyPath 'AllowGameDVR')
    hasRecovery=[IO.File]::Exists((Join-Path $operation.RecoveryRoot 'Original.bin'))
}
$build = 0
try { $build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild) } catch {}
$available = $build -ge 22000 -and $result.policy -cin 'On','Unconfigured' -and $result.gameRecording -cin 'On','Unconfigured'
$result.canDisable = $available -and $result.preference -ceq 'On' -and !$result.hasRecovery
$result.canRestore = $available -and $result.hasRecovery -and $result.preference -cin 'On','Off'
if ($Action -eq 'Inspect') { return [pscustomobject]$result }
if ($Action -eq 'Disable' -and (!$result.canDisable -or $result.policy -cne $ExpectedPolicy -or $result.gameRecording -cne $ExpectedGameRecording)) {
    return [pscustomobject]@{status='RecordingChanged'}
}
if ($Action -eq 'Restore' -and !$result.canRestore) {
    return [pscustomobject]@{status=$(if ($result.hasRecovery) {'RecordingChanged'} else {'RecordingNoRecovery'})}
}
if ($PSCmdlet.ShouldProcess('Record what happened for this Windows account',$Action)) {
    [pscustomobject]@{status=(Invoke-BarqBackgroundRecording @operation -Action $Action)}
}

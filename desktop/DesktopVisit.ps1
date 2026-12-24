#requires -Version 5.1
param(
    [Parameter(Mandatory)][ValidateSet('Before','After','Compare','Inspect','Profile','Scenes')][string]$Action,
    [string]$Source,[string]$Expected,[string]$Evidence,[string]$Settings
)
$ErrorActionPreference='Stop'
$WarningPreference='SilentlyContinue'
$ProgressPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
if ($Action -in 'Profile','Scenes') {
    $file=if ($Action -eq 'Profile') { 'ObsRecordingProfile.ps1' } else { 'ObsSceneCollection.ps1' }
    $mode=if ($Expected) { 'Prepare' } else { 'Preview' }
    $result=& (Join-Path $PSScriptRoot $file) -Action $mode -Source $Source -Expected $Expected
} elseif ($Action -eq 'Inspect') {
    $result=& (Join-Path $PSScriptRoot 'Inspect.ps1')
} else {
    $params=@{Action=$Action}
    if ($Action -ne 'Before') {
        if (!$Source -or !$Expected) { throw 'Missing visit' }
        $params.VisitPath=$Source
        $params.ExpectedVisitHash=$Expected
    }
    if ($Action -ne 'Compare') {
        $params.Conditions=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Settings)) | ConvertFrom-Json
        if ($Evidence) { $params.EvidencePath=$Evidence }
    }
    $result=& (Join-Path $PSScriptRoot 'Measure.ps1') @params
}
ConvertTo-Json -InputObject $result -Depth 16 -Compress

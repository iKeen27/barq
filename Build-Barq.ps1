#requires -Version 5.1
[CmdletBinding()]
param([string]$OutputDirectory,[switch]$StartupLab,[switch]$CleanupLab,[switch]$GameModeLab,[switch]$PowerPlanLab,[switch]$WindowsColorsLab,[switch]$ExplorerOptionsLab,[switch]$FullTweakLab)
$ErrorActionPreference = 'Stop'
if (@($StartupLab,$CleanupLab,$GameModeLab,$PowerPlanLab,$WindowsColorsLab,$ExplorerOptionsLab,$FullTweakLab).Where({$_}).Count -gt 1) { throw 'Choose one lab package.' }
if (!$OutputDirectory) { $OutputDirectory = Join-Path $PSScriptRoot 'dist' }
$files = @(
    'Start-Barq.cmd','Start-Barq.ps1','Inspect.ps1','Measure.ps1','README.md','README.ar.md','docs/GUIDE.md','LICENSE.txt','THIRD-PARTY-NOTICES.md','SmartCleanup.ps1','StartupInspect.ps1','GameMode.ps1','WindowsUpdate.ps1',
    'BackgroundRecording.ps1','FortniteGraphics.ps1','PowerPlan.ps1','GamingSetting.ps1','EthernetSettings.ps1','Hags.ps1','WindowsColors.ps1','ExplorerOptions.ps1','WingetCatalog.ps1','lib/Barq.WinGetRuns.psm1','PortableTools.ps1','ObsRecordingProfile.ps1',
    'ObsSceneCollection.ps1','XboxStartup.ps1','lib/Barq.HagsTracking.psm1','lib/Barq.BackgroundRecording.psm1','lib/Barq.XboxStartup.psm1','lib/Barq.GpuPreference.psm1','lib/Barq.Common.psm1','lib/Barq.Inspect.psm1','lib/Barq.Report.psm1','lib/Barq.Collect.psm1',
    'lib/Barq.Cleanup.psm1','lib/Barq.CleanupNative.cs','lib/Barq.StartupPolicy.psm1','lib/Barq.Links.psm1',
    'Export-CleanupPreview.ps1','cleanup-preview/Start-CleanupPreview.cmd','cleanup-preview/Start-CleanupPreview.ps1','lib/Barq.CustomerCleanup.psm1',
    'XboxServices.ps1','lib/Barq.ServiceInspectNative.cs',
    'lib/Barq.VisitReceipt.psm1',
    'ui/Measure.xaml','ui/en.json','ui/ar.json','ui/app-icons/SOURCES.md','lib/Barq.Tweaks.psd1',
    'vendor/PresentMon/PresentMon-2.3.1-x64.exe','vendor/PresentMon/LICENSE.txt'
)
$files += @(& (Join-Path $PSScriptRoot 'WingetCatalog.ps1') | ForEach-Object {
    $relative = 'ui/app-icons/{0}.png' -f $_.id
    # An app without publisher artwork shows its name only.
    if ([IO.File]::Exists((Join-Path $PSScriptRoot $relative))) { $relative }
})
$name = 'Barq-Measure.zip'
if ($FullTweakLab) {
    $name = 'Barq-FullTweak-Lab.zip'
    $files += 'lab/GameModeQualification.ps1','lab/PowerPlanQualification.ps1','lab/StartupAppGuestGuard.ps1',
        'lab/XboxAccessoryServiceQualification.ps1','lab/README.md'
}
if ($ExplorerOptionsLab) {
    $name = 'Barq-ExplorerOptions-Lab.zip'
    $files += 'lab/ExplorerOptionsQualification.ps1','lab/StartupAppGuestGuard.ps1'
}
if ($WindowsColorsLab) {
    $name = 'Barq-WindowsColors-Lab.zip'
    $files += 'lab/WindowsColorsQualification.ps1','lab/StartupAppGuestGuard.ps1'
}
if ($PowerPlanLab) {
    $name = 'Barq-PowerPlan-Lab.zip'
    $files += 'lab/PowerPlanQualification.ps1','lab/StartupAppGuestGuard.ps1'
}
if ($GameModeLab) {
    $name = 'Barq-GameMode-Lab.zip'
    $files += 'lab/GameModeQualification.ps1','lab/StartupAppGuestGuard.ps1'
}
if ($StartupLab) {
    $name = 'Barq-Startup-Lab.zip'
    $files += 'lab/Start-StartupLab.ps1','lab/StartupLab.xaml','lab/StartupLab.en.json','lab/StartupLab.ar.json',
        'lab/EverythingStartupControl.ps1','lab/StartupAppGuestGuard.ps1','lab/Find-StartupLabTarget.ps1'
}
if ($CleanupLab) {
    $name = 'Barq-Cleanup-Lab.zip'
    $files += 'lab/Start-CleanupLab.ps1','lab/CleanupLab.xaml','lab/CleanupLab.en.json','lab/CleanupLab.ar.json',
        'lab/CleanupGuestGuard.ps1','lab/StartupAppGuestGuard.ps1','lab/Verify-CleanupLabUi.ps1',
        'lab/Verify-CleanupApproval.ps1','lab/Verify-CleanupApprovalSafety.ps1','lab/Barq.WindowSmoke.ps1'
}
if ((& (Join-Path $PSScriptRoot 'PortableTools.ps1') -Action Verify -Id PresentMon).status -ne 'PortableVerified') {
    throw 'PresentMon package digest mismatch.'
}
$directory = [IO.Directory]::CreateDirectory($OutputDirectory)
$zip = Join-Path $directory.FullName $name
$temp = "$zip.$([guid]::NewGuid().ToString('N')).tmp"
Add-Type -AssemblyName System.IO.Compression.FileSystem,System.IO.Compression
try {
    $archive = [IO.Compression.ZipFile]::Open($temp,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($file in $files) {
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,(Join-Path $PSScriptRoot $file),$file)
        }
    } finally { $archive.Dispose() }
    if ([IO.File]::Exists($zip)) { [IO.File]::Replace($temp,$zip,[NullString]::Value) }
    else { [IO.File]::Move($temp,$zip) }
} finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
Get-Item -LiteralPath $zip

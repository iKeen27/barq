#requires -Version 5.1
# Runs every fixture that uses synthetic state only. Guest and Sandbox tests stay in lab/README.md.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$output = [IO.Directory]::CreateDirectory((Join-Path $root ('.verification\fixtures-' + [guid]::NewGuid().ToString('N').Substring(0,8)))).FullName
$shell = Join-Path $PSHOME 'powershell.exe'
$failed = @(foreach ($name in 'ConfigConflicts','DesktopAdvanced','DesktopAppRegistration','DesktopBrowserSettings','DesktopCloudReview',
    'DesktopEssential','DesktopPreferences','DesktopReferenceTools','DesktopShellPreference','DesktopVisit','RecoveryGuide',
    'SystemTools','UpdateMaintenance','UpdateProfile') {
    Write-Host "Running $name"
    & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "Verify-$name.ps1") | Out-Host
    if ($LASTEXITCODE) { $name }
})
foreach ($name in 'DesktopTweakBatch','VisitViews') {
    Write-Host "Running $name"
    & node (Join-Path $PSScriptRoot "Verify-$name.mjs") | Out-Host
    if ($LASTEXITCODE) { $failed += $name }
}
if ($failed.Count) { throw ('Failed: ' + ($failed -join ', ')) }

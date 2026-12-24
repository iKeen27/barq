#requires -Version 5.1
# Inspection only. The registry entries and signatures are in-memory fixtures.
[CmdletBinding()]
param([string]$Handler)
$ErrorActionPreference = 'Stop'
if (!$Handler) { $Handler = Join-Path $PSScriptRoot '..\desktop\DesktopAppReview.ps1' }
$Handler = (Resolve-Path -LiteralPath $Handler).ProviderPath
$machine = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
function Test-Path { param($LiteralPath) $LiteralPath -eq $machine }
function Get-ChildItem {
    param($LiteralPath)
    if ($LiteralPath -ne $machine) { throw 'Unexpected registry root' }
    $record = [pscustomobject]@{PSPath='fixture'}
    $record | Add-Member ScriptMethod GetValue { param($Field) $fixtureName }
    $record
}
function Get-ItemProperty {
    param($LiteralPath)
    if ($LiteralPath -ne 'fixture') { throw 'Unexpected key' }
    [pscustomobject]@{NoRemove=$disabled;Publisher='Microsoft Corporation';UninstallString=$registration;WindowsInstaller=$isMsi;PSChildName=$fixtureCode;PSPath=$fixturePath}
}
function Get-AuthenticodeSignature {
    param($LiteralPath)
    [pscustomobject]@{Status=$trust;SignerCertificate=@{Subject=$fixtureSigner}}
}
function Assert-Inspection($Id,$Expected) {
    $actual = (& $Handler -Id $Id -Action Inspect | ConvertFrom-Json).current
    if ($actual -ne "TweakApp$Expected") { throw "$Id expected $Expected, got $actual" }
}
$disabled=0
$trust='Valid'
$fixtureName='Microsoft OneDrive'
$fixtureSigner='CN=Microsoft Windows, O=Microsoft Corporation, C=US'
$programs=[Environment]::GetFolderPath('ProgramFiles')
$registration='"'+$programs+'\Microsoft OneDrive\25.087.0506.0001\OneDriveSetup.exe"  /uninstall  /allusers '
Assert-Inspection RemoveOneDrive Ready
$original=$registration
foreach ($bad in '_','_1_extra','_a','_1\extra','_1\..') {
    $registration=$original.Replace('0001\',('0001'+$bad+'\'))
    Assert-Inspection RemoveOneDrive WindowsOnly
}
$registration=$original.Replace('0001\','0001_1\')
Assert-Inspection RemoveOneDrive Ready
$trust='NotSigned'
Assert-Inspection RemoveOneDrive Unknown
$trust='Valid'
$registration+='/force'
Assert-Inspection RemoveOneDrive WindowsOnly
$registration='"'+$env:LOCALAPPDATA+'\Microsoft\OneDrive\25.087.0506.0001\OneDriveSetup.exe" /uninstall'
Assert-Inspection RemoveOneDrive WindowsOnly
$fixtureName='Microsoft Edge'
$registration='"'+$programs+'\Microsoft\Edge\Application\140.0.3485.66\Installer\setup.exe" --uninstall --msedge --system-level --verbose-logging'
Assert-Inspection RemoveEdge Unknown
$fixtureSigner='CN=Microsoft Corporation, O=Microsoft Corporation, C=US'
Assert-Inspection RemoveEdge Ready
$calls=[Collections.Generic.List[string]]::new()
$exitCode=532
$failOpen=$false
function Start-Process {
    param($FilePath,$ArgumentList,[switch]$PassThru,[switch]$Wait,$ErrorAction)
    $calls.Add($FilePath)
    if ($FilePath -eq 'ms-settings:appsfeatures') {
        if ($failOpen) {throw 'Settings unavailable'}
        return
    }
    [pscustomobject]@{ExitCode=$exitCode}
}
$preview=& $Handler -Id RemoveEdge -Action Inspect | ConvertFrom-Json
$attempt=& $Handler -Id RemoveEdge -Action Confirm -Expected $preview.token | ConvertFrom-Json
if ($attempt.status -cne 'TweakAppWindowsOpened' -or $calls.Count -ne 2 -or
    $calls[0] -notlike '*\Installer\setup.exe' -or $calls[1] -cne 'ms-settings:appsfeatures') {throw 'Missing Edge handoff'}
$failOpen=$true
$attempt=& $Handler -Id RemoveEdge -Action Confirm -Expected $preview.token | ConvertFrom-Json
if ($attempt.status -cne 'TweakAppEdgeRetained') {throw 'Failed handoff reported as success'}
$calls.Clear()
$exitCode=1602
$attempt=& $Handler -Id RemoveEdge -Action Confirm -Expected $preview.token | ConvertFrom-Json
if ($attempt.status -cne 'TweakAppEdgeRetained' -or $calls.Count -ne 1) {throw 'Unexpected retry on cancellation'}
$disabled=1
Assert-Inspection RemoveEdge Blocked
$disabled=0
$registration+=' --force-uninstall'
Assert-Inspection RemoveEdge WindowsOnly
$isMsi=1
$fixtureCode='{11111111-1111-1111-1111-111111111111}'
$registration='MsiExec.exe /X'+$fixtureCode
$fixturePath='Microsoft.PowerShell.Core\Registry::HKEY_CURRENT_USER\SOFTWARE\Example'
Assert-Inspection RemoveEdge Unknown
$fixturePath='Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Example'
$fixtureCode='{22222222-2222-2222-2222-222222222222}'
Assert-Inspection RemoveEdge Unknown
$registration+=' /quiet'
Assert-Inspection RemoveEdge WindowsOnly
'PASS desktop registration checks'

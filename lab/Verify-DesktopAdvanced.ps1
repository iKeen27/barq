#requires -Version 5.1
# Local fixture only. Replace platform reads in the staged copy before inspection.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $root ('.verification\advanced-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$stage\lib"
foreach ($file in 'DesktopTweaks.ps1','DesktopPreferences.ps1','DesktopAdvanced.ps1') {
    if (!(Select-String -SimpleMatch $file -Path "$root\desktop\Build-Desktop.ps1")) { throw $file }
    Copy-Item "$root\desktop\$file" $stage
}
function Assert-Equal($Actual,$Expected) {
    if ($Actual -cne $Expected) { throw "Expected $Expected, got $Actual" }
}
. "$stage\DesktopPreferences.ps1"
. "$stage\DesktopAdvanced.ps1"
foreach ($i in 0..3) {
    Assert-Equal (Convert-PreferenceValue DWord $i VisualEffects) @('SystemDefault','Appearance','Performance','Custom')[$i]
}
Assert-Equal (Convert-PreferenceValue String '2' VisualEffects) Unknown
Assert-Equal (Convert-PreferenceValue DWord 4 VisualEffects) Unknown
Assert-Equal (Convert-PreferenceValue String '0' MinAnimate) Off
Assert-Equal (Convert-PreferenceValue DWord 1 MinAnimate) Unknown
Assert-Equal (Convert-PreferenceValue DWord 2 AppPrivacyPolicy) ForceDeny
Assert-Equal (Convert-PreferenceValue DWord 3 AppPrivacyPolicy) Unknown
Assert-Equal (Convert-PreferenceValue DWord -1 UnsignedNumber) 'Value:4294967295'
Assert-Equal (Convert-PreferenceValue String 1 UnsignedNumber) Unknown
Assert-Equal (Convert-PreferenceValue QWord 1 HardwareUtc) On
Assert-Equal (Convert-PreferenceValue DWord 0 HardwareUtc) Off
Assert-Equal (Convert-PreferenceValue QWord 2 HardwareUtc) Unknown
$lines = @('# 127.0.0.1 adobe.com','0.0.0.0 a.adobe.com A.Adobe.Com. # b.adobe.com','::1 test.adobe.io','192.0.2.1 adobe.io','127.0.0.1 fakeadobe.com adobe.com.invalid')
Assert-Equal (Measure-AdobeRedirects $lines) 'Value:2'
$hostsFixture = Join-Path $stage 'hosts.fixture'
Set-Content $hostsFixture -Value $lines -Encoding ASCII
$helper = "$stage\DesktopAdvanced.ps1"
$source = Get-Content $helper -Raw
$target = "Join-Path ([Environment]::SystemDirectory) 'drivers\etc\hosts'"
if (!$source.Contains($target)) { throw 'Hosts fixture mismatch' }
Set-Content $helper -Value $source.Replace($target,'$hostsFixture') -Encoding UTF8
Add-Content $helper -Encoding UTF8 -Value @'

function Read-PreferenceValue($Path,$Name,$Mode='Flag') {
    if ($Name -in 'LetAppsRunInBackground','GlobalUserDisabled','NoViewContextMenu','VisualFXSetting','MinAnimate') {
        if ($deny) { return 'Unknown' }
        if ($Name -eq 'MinAnimate') { return Convert-PreferenceValue String '1' $Mode }
        if ($Name -eq 'GlobalUserDisabled') { return 'Unset' }
    }
    if ($Name -eq 'DisabledComponents') { return $savedMask }
    Convert-PreferenceValue DWord 1 $Mode
}
function Get-CimInstance($ClassName,$Filter,$Property,$ErrorAction) {
    if ($deny -or $ClassName -ne 'Win32_Service' -or $Filter -ne "Name='WSearch'") { throw 'Denied' }
    [pscustomobject]@{Name='WSearch'; StartMode='Manual'; State='Running'}
}
function Get-NetPrefixPolicy {
    if ($deny) { throw 'Denied' }
    [pscustomobject]@{ Prefix='::ffff:0:0/96'; Precedence=$priority }
    [pscustomobject]@{ Prefix='::/0'; Precedence=40 }
}
function Get-NetTeredoConfiguration {
    if ($deny) { throw 'Denied' }
    [pscustomobject]@{Type='Disabled'}
}
function Get-WindowsReservedStorageState {
    param([switch]$Online)
    if ($deny -or !$Online) { throw 'Denied' }
    [pscustomobject]@{ReservedStorageState='Enabled'}
}
function Get-Item($LiteralPath,[switch]$Force,$ErrorAction) {
    if ($deny) { throw 'Denied' }
    [pscustomobject]@{PSIsContainer=$true; Attributes=0; Length=128}
}
function Get-Acl($LiteralPath,$ErrorAction) {
    $acl = New-Object psobject
    $acl | Add-Member ScriptMethod GetAccessRules {
        [pscustomobject]@{IdentityReference=@{Value='S-1-1-0'}; AccessControlType='Deny'; FileSystemRights=2; PropagationFlags=0}
    }
    $acl
}
'@
$engine = "$stage\DesktopTweaks.ps1"
$catalog = & $engine -Action Catalog | ConvertFrom-Json
$rows = @($catalog | Where-Object Page -eq AdvancedReview)
Assert-Equal $rows.Count 15
Assert-Equal @($catalog.Id | Sort-Object -Unique).Count $catalog.Count
$locales = foreach ($language in 'en','ar') {
    Get-Content "$root\ui\$language.json" -Raw -Encoding UTF8 | ConvertFrom-Json
}
$hostSource = Get-Content "$root\desktop\host\AppsOperations.cs" -Raw
$savedMask = 'Value:32'
$priority = 35
$deny = $false
function Read-Fixture($Name) {
    $result = & $engine -Action Inspect -Id $Name | ConvertFrom-Json
    Assert-Equal $result.options.Count 0
    $result.readings
}
$expected = @{
    BackgroundApps='TweakReviewForceAllow,TweakReviewUnset'; ClassicContextMenu='TweakReviewOn'
    PerformanceEffects='TweakReviewAppearance,TweakReviewOn'; SearchIndexing='TweakReviewManual,TweakReviewRunning'
    AdobeHosts='Value:2'; HardwareUtc='TweakReviewOn'; ReservedStorage='TweakReviewOn'
    Ipv6Components='TweakReviewOff,TweakReviewOff'; PreferIpv4='TweakReviewOn,TweakReviewIpv6'
    LogitechAssistant='TweakReviewPresent'; RazerInstaller='TweakReviewPresent,TweakReviewOn'
    RdpWarnings='Value:1,TweakReviewOn'; ServiceHostSplit='Value:1'
    NotificationCenter='TweakReviewOn,TweakReviewOn'; Teredo='TweakReviewDisabled,TweakReviewOff,TweakReviewOff'
}
foreach ($row in $rows) {
    Assert-Equal $row.Tier Native
    Assert-Equal $row.Category Advanced
    $readings = @(Read-Fixture $row.Id)
    Assert-Equal ($readings.value -join ',') $expected[$row.Id]
    $keys = @($row.Label,$row.Warning,$row.Scope,"TweakHover$($row.Id)",'TweakCategoryAdvanced') + $readings.label
    if ($row.Destination) {
        if (!$hostSource.Contains('"' + $row.Destination + '"')) { throw $row.Destination }
        $keys += $row.Label + 'Open'
    }
    foreach ($key in $keys + $readings.value) {
        if ($key -match '^Value:\d+$') { continue }
        foreach ($locale in $locales) { if (!$locale.$key) { throw "Missing $key" } }
    }
    foreach ($action in 'Apply','Restore') {
        Assert-Equal (& $engine -Action $action -Id $row.Id | ConvertFrom-Json).status TweakUnavailable
    }
}
$priority = 45
$savedMask = 'Value:25'
Assert-Equal ((Read-Fixture Ipv6Components).value -join ',') 'TweakReviewOn,TweakReviewOn'
Assert-Equal ((Read-Fixture PreferIpv4).value -join ',') 'TweakReviewOff,TweakReviewIpv4'
Assert-Equal ((Read-Fixture Teredo).value -join ',') 'TweakReviewDisabled,TweakReviewOn,TweakReviewOn'
$savedMask = 'Unset'
$priority = 40
Assert-Equal ((Read-Fixture PreferIpv4).value -join ',') 'TweakReviewUnset,TweakReviewEqual'
$savedMask = 'Value:256'
$deny = $true
foreach ($name in 'AdobeHosts','Ipv6Components','PreferIpv4','ReservedStorage','LogitechAssistant','Teredo','BackgroundApps','ClassicContextMenu','PerformanceEffects','SearchIndexing') {
    foreach ($reading in (Read-Fixture $name)) { Assert-Equal $reading.value TweakReviewUnknown }
}
"PASS: $($catalog.Count) entries, 15 advanced reviews, EN/AR, independent network flags, synthetic ACLs and redirects, denied reads and 30 rejected writes."

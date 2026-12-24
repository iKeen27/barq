#requires -Version 5.1
# Synthetic inputs only. No registry access, package queries or power API calls.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $root ('.verification\preferences-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$stage\lib"
Copy-Item "$root\desktop\DesktopTweaks.ps1","$root\desktop\DesktopPreferences.ps1" $stage
. "$stage\DesktopPreferences.ps1"
function Check($Actual, $Expected) {
    if ($Actual -cne $Expected) { throw "Expected $Expected, got $Actual" }
}
Check (Convert-PreferenceValue DWord 1 Inverted) Off
Check (Convert-PreferenceValue DWord 0 Inverted) On
Check (Convert-PreferenceValue DWord 2 Flag) Unknown
Check (Convert-PreferenceValue String '1' Flag) Unknown
Check (Convert-PreferenceValue String '2147483650' NumLock) On
Check (Convert-PreferenceValue String '2147483648' NumLock) Off
Check (Convert-PreferenceValue String 'hide:apps;home' Home) Hidden
Check (Convert-PreferenceValue String 'showonly:home;apps' Home) Visible
Check (Convert-PreferenceValue String 'showonly:apps' Home) Hidden
Check (Convert-PreferenceValue String 'hide:homepage' Home) Visible
Check (Convert-PreferenceValue String 'hide:' Home) Unknown
Check (Convert-PreferenceValue String Allow LocationConsent) On
Check (Convert-PreferenceValue String Deny LocationConsent) Off
Check (Convert-PreferenceValue String Ask LocationConsent) Unknown
Check (Convert-PreferenceValue DWord 1 LocationConsent) Unknown
Check (Convert-PreferenceValue String '1' LocationPolicy) Unknown
Check (Convert-PreferenceValue DWord 3 LocationPolicy) Unknown
Check (Convert-PreferenceValue DWord 0 LocationPolicy) UserChoice
Check (Convert-PreferenceValue DWord 1 LocationPolicy) ForceAllow
Check (Convert-PreferenceValue DWord 2 LocationPolicy) ForceDeny
Check (Convert-PreferenceValue DWord 4 DiagnosticPolicy) Unknown
Check (Convert-PreferenceValue String '3' DiagnosticPolicy) Unknown
Check (Convert-PreferenceValue DWord 0 DiagnosticPolicy) DiagnosticZero
Check (Convert-PreferenceValue DWord 2 DiagnosticPolicy) DiagnosticLegacy

$helper = "$stage\DesktopPreferences.ps1"
$source = Get-Content $helper -Raw
Check ($source -match "(?s)@'(.+?)'@") $true
Add-Type -TypeDefinition $Matches[1]
Add-Content $helper -Encoding UTF8 -Value @'

function Read-PreferenceValue($Path,$Name,$Mode) {
    if ($Name -eq 'AllowNewsAndInterests') {
        if ($Path -ne 'HKLM\SOFTWARE\Policies\Microsoft\Dsh') { throw 'Unexpected policy path' }
        return 'Off'
    }
    if ($Name -eq 'DisableWidgetsBoard') {
        if ($Path -ne 'HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\NewsAndInterests') { throw 'Unexpected policy path' }
        return 'On'
    }
    if ($Name -eq 'TaskbarDa') {
        if ($Path -ne 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced') { throw 'Unexpected path' }
        return $simulatedPreference
    }
    if ($Name -eq 'DCSettingIndex') { return 'Off' }
    if ($Name -eq 'InitialKeyboardIndicators') { return 'Unset' }
    if ($Name -eq 'SettingsPageVisibility') { return 'Visible' }
    'On'
}
function Get-NewOutlookRegistration { 'Absent' }
function Get-PreferenceSleepSupport { $simulatedSupport }
'@
$engine = "$stage\DesktopTweaks.ps1"
$catalog = & $engine -Action Catalog | ConvertFrom-Json
$rows = @($catalog | Where-Object Page -eq PreferenceReview)
Check $rows.Count 11
Check @($catalog.Id | Sort-Object -Unique).Count $catalog.Count
$locales = foreach ($language in 'en','ar') {
    Get-Content "$root\ui\$language.json" -Raw -Encoding UTF8 | ConvertFrom-Json
}
$simulatedSupport = 'Supported'
foreach ($row in $rows) {
    Check $row.Tier Native
    Check $row.Category Personalization
    $result = & $engine -Action Inspect -Id $row.Id | ConvertFrom-Json
    Check $result.options.Count 0
    if (!$result.readings.Count) { throw $row.Id }
    if ($row.Id -eq 'S0Network') { Check ($result.readings.value -join ',') 'TweakReviewSupported,TweakReviewOn,TweakReviewOff' }
    if ($row.Id -eq 'SettingsHome') { Check $result.readings.Count 2 }
    foreach ($locale in $locales) {
        foreach ($key in @($row.Label,$row.Warning,$row.Scope,"TweakHover$($row.Id)",'TweakReviewNote','TweakReviewBadge') + $result.readings.label + $result.readings.value) {
            if (!$locale.$key) { throw "Missing $key" }
        }
    }
    foreach ($action in 'Apply','Restore') {
        Check (& $engine -Action $action -Id $row.Id | ConvertFrom-Json).status TweakUnavailable
    }
}
foreach ($simulatedSupport in 'Unsupported','Unknown') {
    $result = & $engine -Action Inspect -Id S0Network | ConvertFrom-Json
    Check $result.readings.Count 1
    Check $result.readings[0].value "TweakReview$simulatedSupport"
}
foreach ($id in 'WidgetsButton') {
    foreach ($simulatedPreference in 'On','Off','Unset','Unknown') {
        $result = & $engine -Action Inspect -Id $id | ConvertFrom-Json
        Check $result.readings.Count 3
        Check $result.readings[0].value "TweakReview$simulatedPreference"
        Check $result.readings[1].value TweakReviewOff
        Check $result.readings[2].value TweakReviewOn
        foreach ($locale in $locales) {
            foreach ($key in $result.readings.label + $result.readings.value) {
                if (!$locale.$key) { throw "Missing $key" }
            }
        }
    }
    foreach ($action in 'Apply','Restore') {
        Check (& $engine -Action $action -Id $id | ConvertFrom-Json).status TweakUnavailable
    }
}
Add-Content $helper -Encoding UTF8 -Value @'
function Read-PreferenceValue($Path,$Name,$Mode) {
    if ($denied) { return 'Unknown' }
    switch ("$Path\$Name") {
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\System\EnableActivityFeed' { return 'Unset' }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\System\PublishUserActivities' { return 'Off' }
        'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location\Value' { return Convert-PreferenceValue String Allow $Mode }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors\DisableLocation' { return 'Off' }
        'HKCU\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors\DisableLocation' { return 'On' }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy\LetAppsAccessLocation' { return Convert-PreferenceValue DWord 2 $Mode }
        'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection\AllowTelemetry' { return Convert-PreferenceValue DWord 3 $Mode }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection\AllowTelemetry' { return Convert-PreferenceValue DWord 1 $Mode }
        'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo\Enabled' { return 'On' }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo\DisabledByGroupPolicy' { return 'On' }
        default { throw "Unexpected privacy read $Path\$Name" }
    }
}
'@
$privacy = @($catalog | Where-Object Page -eq PrivacyReview)
Check $privacy.Count 4
$expected = @{
    ActivityHistory='TweakReviewUnset,TweakReviewOff'
    LocationAccess='TweakReviewOn,TweakReviewOff,TweakReviewOn,TweakReviewForceDeny'
    OptionalDiagnostics='TweakReviewDiagnosticOptional,TweakReviewDiagnosticRequired'
    AdvertisingId='TweakReviewOn,TweakReviewOn'
}
$hostSource=Get-Content "$root\desktop\host\AppsOperations.cs" -Raw
foreach ($row in $privacy) {
    $denied=$false
    Check $row.Tier Native
    Check ($hostSource.Contains('"'+$row.Destination+'" => "ms-settings:')) $true
    $result=& $engine -Action Inspect -Id $row.Id | ConvertFrom-Json
    Check $result.options.Count 0
    Check ($result.readings.value -join ',') $expected[$row.Id]
    foreach ($locale in $locales) {
        foreach ($key in @($row.Label,$row.Warning,$row.Scope,"TweakHover$($row.Id)",'TweakOpenSettings','TweakReviewUserChoice','TweakReviewForceAllow','TweakReviewDiagnosticZero','TweakReviewDiagnosticLegacy') + $result.readings.label + $result.readings.value) {
            if (!$locale.$key) { throw "Missing $key" }
        }
    }
    $denied=$true
    $failed=& $engine -Action Inspect -Id $row.Id | ConvertFrom-Json
    Check $failed.readings.Count $result.readings.Count
    foreach ($reading in $failed.readings) { Check $reading.value TweakReviewUnknown }
    foreach ($action in 'Apply','Restore') { Check (& $engine -Action $action -Id $row.Id | ConvertFrom-Json).status TweakUnavailable }
}
"PASS: $($catalog.Count) entries, 11 guided preferences, Widgets, 10 privacy readings, both locales, 32 rejected writes, denied reads and conflicting policies."

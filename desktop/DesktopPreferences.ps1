#requires -Version 5.1
# Loaded only by the native preference inspector. Do not expose raw registry data.
function Read-PreferenceValue($Path, $Name, $Mode = 'Flag') {
    $key = $null
    try {
        $root = switch ($Path.Split('\')[0]) {
            'HKLM' { [Microsoft.Win32.Registry]::LocalMachine }
            'HKCU' { [Microsoft.Win32.Registry]::CurrentUser }
            'HKU'  { [Microsoft.Win32.Registry]::Users }
            default { throw 'Unknown preference hive' }
        }
        $key = $root.OpenSubKey($Path.Substring($Path.IndexOf('\') + 1), $false)
        if (!$key -or $key.GetValueNames() -notcontains $Name) { return 'Unset' }
        $kind = $key.GetValueKind($Name)
        $value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        Convert-PreferenceValue $kind $value $Mode
    } catch { 'Unknown' }
    finally { if ($key) { $key.Dispose() } }
}

function Get-ServiceReviewRows([switch]$SearchOnly) {
    $names = if ($SearchOnly) { 'WSearch' } else { 'SysMain','WSearch','Spooler' }
    $filter = ($names | ForEach-Object { "Name='$_'" }) -join ' OR '
    try {
        $services = @(Get-CimInstance -ClassName Win32_Service -Filter $filter -Property Name,State,StartMode -ErrorAction Stop)
    } catch { $services = @() }
    foreach ($name in $names) {
        $service = @($services | Where-Object Name -eq $name)
        $mode = $state = 'Unknown'
        if ($service.Count -eq 1) {
            if ($service[0].StartMode -in 'Auto','Manual','Disabled') { $mode = $service[0].StartMode }
            if ($service[0].State -in 'Running','Stopped','Paused') { $state = $service[0].State }
        }
        @{ label="TweakEssentialField$($name)Mode"; value="TweakReview$mode" }
        @{ label="TweakEssentialField$($name)State"; value="TweakReview$state" }
    }
}

function Convert-PreferenceValue($Kind, $Value, $Mode) {
    if ($null -eq $Value) { return 'Unknown' }
    if ($Mode -eq 'VisualEffects') {
        if ($Kind -ne 'DWord' -or $Value -notin 0,1,2,3) { return 'Unknown' }
        return @('SystemDefault','Appearance','Performance','Custom')[$Value]
    }
    if ($Mode -eq 'MinAnimate') {
        if ($Kind -ne 'String' -or $Value -notin '0','1') { return 'Unknown' }
        if ($Value -eq '1') { return 'On' }
        return 'Off'
    }
    if ($Mode -eq 'StartupTask') {
        if ($Kind -ne 'DWord' -or $Value -notin 0,1,2,3,4) { return 'Unknown' }
        return @('Off','OffByUser','On','OffByPolicy','OnByPolicy')[$Value]
    }
    if ($Mode -eq 'LocationConsent') {
        if ($Kind -ne 'String') { return 'Unknown' }
        if ($Value -eq 'Allow') { return 'On' }
        if ($Value -eq 'Deny') { return 'Off' }
        return 'Unknown'
    }
    if ($Mode -in 'LocationPolicy','AppPrivacyPolicy') {
        if ($Kind -ne 'DWord' -or $Value -notin 0,1,2) { return 'Unknown' }
        return @('UserChoice','ForceAllow','ForceDeny')[$Value]
    }
    if ($Mode -eq 'DiagnosticPolicy') {
        if ($Kind -ne 'DWord' -or $Value -notin 0,1,2,3) { return 'Unknown' }
        return @('DiagnosticZero','DiagnosticRequired','DiagnosticLegacy','DiagnosticOptional')[$Value]
    }
    if ($Mode -eq 'UnsignedNumber') {
        if ($Kind -ne 'DWord') { return 'Unknown' }
        return 'Value:' + [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$Value), 0)
    }
    if ($Mode -eq 'HardwareUtc' -and $Kind -eq 'QWord' -and $Value -in 0,1) {
        if ($Value -eq 1) { return 'On' }
        return 'Off'
    }
    if ($Mode -eq 'Download') {
        if ($Kind -ne 'DWord') { return 'Unknown' }
        switch ($Value) {
            0 { return 'HttpOnly' }
            1 { return 'Lan' }
            2 { return 'Group' }
            3 { return 'Internet' }
            99 { return 'Simple' }
            100 { return 'Bypass' }
            default { return 'Unknown' }
        }
    }
    if ($Mode -eq 'LegacyLayout') {
        if ($Kind -ne 'DWord') { return 'Unknown' }
        if ($Value -eq 1) { return 'Present' }
        return 'Other'
    }
    if ($Mode -eq 'Home') {
        if ($Kind -ne 'String' -or $Value -notmatch '^(hide|showonly):(.+)$') { return 'Unknown' }
        $hide = $Matches[1] -eq 'hide'
        $pages = $Matches[2].Split(';').Trim()
        if ($pages -contains '') { return 'Unknown' }
        if ($hide -eq ($pages -contains 'home')) { return 'Hidden' }
        return 'Visible'
    }
    if ($Mode -eq 'NumLock') {
        [uint32]$flags = 0
        if ($Kind -ne 'String' -or ![uint32]::TryParse($Value, [ref]$flags)) { return 'Unknown' }
        if ($flags -band 2) { return 'On' }
        return 'Off'
    }
    if ($Kind -ne 'DWord' -or $Value -notin 0,1) { return 'Unknown' }
    if (($Value -eq 1) -xor ($Mode -eq 'Inverted')) { return 'On' }
    'Off'
}

function Get-PrivacyReadings($PreferenceId) {
    # Fixed preference names only. Never enumerate apps, activities or identifiers.
    function PrivacyRow($Label,$Path,$Name,$Mode='Flag') {
        $state = Read-PreferenceValue $Path $Name $Mode
        @{label="TweakPrivacy$Label";value="TweakReview$state"}
    }
    $policy = 'HKLM\SOFTWARE\Policies\Microsoft\Windows'
    $windows = 'SOFTWARE\Microsoft\Windows\CurrentVersion'
    switch ($PreferenceId) {
        ActivityHistory {
            PrivacyRow FeedPolicy "$policy\System" EnableActivityFeed
            PrivacyRow PublishPolicy "$policy\System" PublishUserActivities
        }
        LocationAccess {
            PrivacyRow LocationDevice "HKLM\$windows\CapabilityAccessManager\ConsentStore\location" Value LocationConsent
            PrivacyRow LocationDeviceBlock "$policy\LocationAndSensors" DisableLocation
            PrivacyRow LocationAccountBlock 'HKCU\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors' DisableLocation
            PrivacyRow LocationApps "$policy\AppPrivacy" LetAppsAccessLocation LocationPolicy
        }
        OptionalDiagnostics {
            PrivacyRow DiagnosticSaved "HKLM\$windows\Policies\DataCollection" AllowTelemetry DiagnosticPolicy
            PrivacyRow DiagnosticPolicy "$policy\DataCollection" AllowTelemetry DiagnosticPolicy
        }
        AdvertisingId {
            PrivacyRow AdPreference "HKCU\$windows\AdvertisingInfo" Enabled
            PrivacyRow AdBlock "$policy\AdvertisingInfo" DisabledByGroupPolicy
        }
    }
}

function Get-PreferenceSleepSupport($SleepId) {
    try {
        if (!('BarqSleepSupport' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System.Runtime.InteropServices;
public static class BarqSleepSupport {
    // SYSTEM_POWER_CAPABILITIES in Windows 11 SDK winnt.h, modern NTDDI branch.
    [StructLayout(LayoutKind.Explicit, Size = 76)]
    public struct Capabilities {
        [FieldOffset(5)] public byte SystemS3;
        [FieldOffset(20)] public byte AoAc;
    }
    [DllImport("powrprof.dll")]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    [return: MarshalAs(UnmanagedType.U1)]
    private static extern bool GetPwrCapabilities(out Capabilities data);
    public static string Read(bool modern) {
        Capabilities data;
        if (!GetPwrCapabilities(out data)) return "Unknown";
        return (modern ? data.AoAc : data.SystemS3) != 0 ? "Supported" : "Unsupported";
    }
}
'@
        }
        [BarqSleepSupport]::Read($SleepId -eq 'S0Network')
    } catch { 'Unknown' }
}

function Get-NewOutlookRegistration {
    try {
        if (Get-AppxPackage -Name Microsoft.OutlookForWindows -ErrorAction Stop) { return 'Installed' }
        'Absent'
    } catch { 'Unknown' }
}

function Get-PreferenceReadings($PreferenceId) {
    function Reading($Label, $State) { @{ label=$Label; value="TweakReview$State" } }
    $policy = 'HKLM\SOFTWARE\Policies\Microsoft\Windows'
    $control = 'HKLM\SYSTEM\CurrentControlSet\Control'
    $explorer = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    $label = 'TweakReviewSaved'
    $state = switch ($PreferenceId) {
        'BsodVerbose' { Read-PreferenceValue "$control\CrashControl" DisplayParameters }
        'LongPaths' { Read-PreferenceValue "$control\FileSystem" LongPathsEnabled }
        'LockScreen' { Read-PreferenceValue "$policy\Personalization" NoLockScreen }
        'LogonBlur' { Read-PreferenceValue "$policy\System" DisableAcrylicBackgroundOnLogon Inverted }
        'LogonVerbose' { Read-PreferenceValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' VerboseStatus }
        'NewOutlook' { $label = 'TweakAccount'; Get-NewOutlookRegistration }
        'StartupNumLock' { Read-PreferenceValue 'HKU\.DEFAULT\Control Panel\Keyboard' InitialKeyboardIndicators NumLock }
        'StartBing' {
            $label = 'TweakReviewBlock'
            Read-PreferenceValue 'HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer' DisableSearchBoxSuggestions
        }
        'SettingsHome' {
            Reading TweakDevice (Read-PreferenceValue "HKLM\$explorer" SettingsPageVisibility Home)
            Reading TweakAccount (Read-PreferenceValue "HKCU\$explorer" SettingsPageVisibility Home)
        }
        { $_ -in 'S0Network','S3Sleep' } {
            $support = Get-PreferenceSleepSupport $PreferenceId
            Reading TweakReviewSupport $support
            if ($PreferenceId -eq 'S0Network' -and $support -eq 'Supported') {
                $standby = 'HKLM\SOFTWARE\Policies\Microsoft\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9'
                Reading TweakReviewAC (Read-PreferenceValue $standby ACSettingIndex)
                Reading TweakReviewDC (Read-PreferenceValue $standby DCSettingIndex)
            }
        }
        default { throw 'Unknown preference' }
    }
    if ($state -is [string]) { Reading $label $state } else { $state }
}

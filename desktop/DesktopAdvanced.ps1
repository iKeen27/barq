#requires -Version 5.1
# Read local configuration only. Never return hostnames, file paths or account identifiers.
function Measure-AdobeRedirects($Lines) {
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($line in $Lines) {
        $parts = $line.Split('#')[0].Trim() -split '\s+'
        if ($parts.Count -lt 2) { continue }
        $address = $null
        if (![Net.IPAddress]::TryParse($parts[0], [ref]$address)) { continue }
        if (![Net.IPAddress]::IsLoopback($address) -and !$address.Equals([Net.IPAddress]::Any) -and
            !$address.Equals([Net.IPAddress]::IPv6Any)) { continue }
        foreach ($name in $parts[1..($parts.Count-1)]) {
            if ($name -match '^(?:[a-z0-9_-]+\.)*adobe\.(com|io)\.?$') {
                $null = $names.Add($name.TrimEnd('.'))
            }
        }
    }
    "Value:$($names.Count)"
}

function Get-VendorRestriction($Vendor) {
    $folder = switch ($Vendor) {
        'LogitechAssistant' { Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'LogiDownloadAssistant' }
        'RazerInstaller' { Join-Path ([Environment]::GetFolderPath('Windows')) 'Installer\Razer' }
        default { throw 'Unknown vendor' }
    }
    try {
        $item = Get-Item -LiteralPath $folder -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return 'Unknown' }
        $acl = Get-Acl -LiteralPath $folder -ErrorAction Stop
        foreach ($rule in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
            if ($rule.IdentityReference.Value -eq 'S-1-1-0' -and $rule.AccessControlType -eq 'Deny' -and
                ($rule.FileSystemRights -band [Security.AccessControl.FileSystemRights]::CreateFiles) -and
                !($rule.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly)) {
                return 'Present'
            }
        }
        'None'
    } catch [System.Management.Automation.ItemNotFoundException] { 'FolderAbsent' }
    catch { 'Unknown' }
}

function Get-AddressPriority {
    $policies = @(Get-NetPrefixPolicy -ErrorAction Stop)
    $v4 = @($policies | Where-Object Prefix -eq '::ffff:0:0/96')
    $v6 = @($policies | Where-Object Prefix -eq '::/0')
    if ($v4.Count -ne 1 -or $v6.Count -ne 1 -or $null -eq $v4[0].Precedence -or $null -eq $v6[0].Precedence) {
        return 'Unknown'
    }
    $difference = [long]$v4[0].Precedence - [long]$v6[0].Precedence
    if ($difference -gt 0) { return 'Ipv4' }
    if ($difference -lt 0) { return 'Ipv6' }
    'Equal'
}

function Get-AdvancedReadingValue($Source) {
    switch ($Source) {
        'AdobeHosts' {
            $file = Join-Path ([Environment]::SystemDirectory) 'drivers\etc\hosts'
            $info = Get-Item -LiteralPath $file -Force -ErrorAction Stop
            if ($info.Length -gt 8MB -or ($info.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return 'Unknown' }
            Measure-AdobeRedirects ([IO.File]::ReadLines($file))
        }
        'ReservedStorage' {
            $storage = Get-WindowsReservedStorageState -Online -ErrorAction Stop
            switch ([string]$storage.ReservedStorageState) {
                'Enabled' { 'On' }
                'Disabled' { 'Off' }
                default { 'Unknown' }
            }
        }
        'PreferIpv4' { Get-AddressPriority }
        'Teredo' {
            $type = [string](Get-NetTeredoConfiguration -ErrorAction Stop).Type
            switch ($type) {
                'Disabled' { 'Disabled' }
                'Default' { 'SystemDefault' }
                'Automatic' { 'Auto' }
                { $_ -in 'Client','EnterpriseClient','NATawareClient' } { 'ClientMode' }
                { $_ -in 'Server','Relay' } { 'ServerMode' }
                default { 'Unknown' }
            }
        }
        default { throw 'Unknown inspection source' }
    }
}

function Get-AdvancedReadings($Item) {
    function New-AdvancedRow($Name, $State) {
        $value = if ($State -match '^Value:\d+$') { $State } else { "TweakReview$State" }
        @{ label="TweakAdvancedField$Name"; value=$value }
    }
    function Read-LocalState($Source) {
        try { Get-AdvancedReadingValue $Source } catch { 'Unknown' }
    }
    function Get-SavedFlag($Number, $Mask) {
        if ($Number -eq 'Unset') { return 'Unset' }
        if ($Number -notmatch '^Value:(\d+)$' -or [long]$Matches[1] -gt 255) { return 'Unknown' }
        if ([long]$Matches[1] -band $Mask) { return 'On' }
        'Off'
    }
    $control = 'HKLM\SYSTEM\CurrentControlSet\Control'
    $current = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion'
    if ($Item -in 'Ipv6Components','PreferIpv4','Teredo') {
        $flags = Read-PreferenceValue 'HKLM\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters' DisabledComponents UnsignedNumber
    }
    switch ($Item) {
        'BackgroundApps' {
            New-AdvancedRow BackgroundPolicy (Read-PreferenceValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' LetAppsRunInBackground AppPrivacyPolicy)
            New-AdvancedRow BackgroundBlock (Read-PreferenceValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' GlobalUserDisabled)
        }
        'ClassicContextMenu' {
            New-AdvancedRow ContextBlock (Read-PreferenceValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' NoViewContextMenu)
        }
        'PerformanceEffects' {
            New-AdvancedRow EffectsPreset (Read-PreferenceValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' VisualFXSetting VisualEffects)
            New-AdvancedRow WindowAnimation (Read-PreferenceValue 'HKCU\Control Panel\Desktop\WindowMetrics' MinAnimate MinAnimate)
        }
        'SearchIndexing' { Get-ServiceReviewRows -SearchOnly }
        'AdobeHosts' { New-AdvancedRow Redirects (Read-LocalState $Item) }
        'HardwareUtc' { New-AdvancedRow HardwareUtc (Read-PreferenceValue "$control\TimeZoneInformation" RealTimeIsUniversal HardwareUtc) }
        'ReservedStorage' { New-AdvancedRow Reserved (Read-LocalState $Item) }
        'Ipv6Components' {
            New-AdvancedRow DisableNative (Get-SavedFlag $flags 0x10)
            New-AdvancedRow DisableTunnels (Get-SavedFlag $flags 0x01)
        }
        'PreferIpv4' {
            New-AdvancedRow PreferFlag (Get-SavedFlag $flags 0x20)
            New-AdvancedRow Priority (Read-LocalState $Item)
        }
        'Teredo' {
            New-AdvancedRow TeredoMode (Read-LocalState $Item)
            New-AdvancedRow DisableTeredo (Get-SavedFlag $flags 0x08)
            New-AdvancedRow DisableTunnels (Get-SavedFlag $flags 0x01)
        }
        { $_ -in 'LogitechAssistant','RazerInstaller' } {
            New-AdvancedRow FolderRule (Get-VendorRestriction $Item)
            if ($Item -eq 'RazerInstaller') {
                New-AdvancedRow CoInstallers (Read-PreferenceValue "$current\Device Installer" DisableCoInstallers)
            }
        }
        'RdpWarnings' {
            New-AdvancedRow DialogVersion (Read-PreferenceValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services\Client' RedirectionWarningDialogVersion UnsignedNumber)
            New-AdvancedRow Consent (Read-PreferenceValue 'HKCU\SOFTWARE\Microsoft\Terminal Server Client' RdpLaunchConsentAccepted)
        }
        'ServiceHostSplit' { New-AdvancedRow Threshold (Read-PreferenceValue $control SvcHostSplitThresholdInKB UnsignedNumber) }
        'NotificationCenter' {
            New-AdvancedRow BlockCenter (Read-PreferenceValue 'HKCU\Software\Policies\Microsoft\Windows\Explorer' DisableNotificationCenter)
            New-AdvancedRow Toast (Read-PreferenceValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications' ToastEnabled)
        }
        default { throw 'Unknown advanced review' }
    }
}

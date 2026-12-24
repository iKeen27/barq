#requires -Version 5.1
# Native reviews return only localization keys and numeric restore point IDs.
function Get-EssentialSystemValue($Item) {
    switch ($Item) {
        'RestorePoint' {
            $latest = Get-CimInstance -Namespace root/default -ClassName SystemRestore -Property SequenceNumber -ErrorAction Stop |
                Sort-Object SequenceNumber -Descending | Select-Object -First 1
            if (!$latest) { return 'None' }
            if ($latest.SequenceNumber -match '^\d+$') { return "Value:$($latest.SequenceNumber)" }
            return 'Unknown'
        }
        'BitLocker' {
            $drive = [IO.Path]::GetPathRoot([Environment]::SystemDirectory).TrimEnd('\')
            $volume = Get-CimInstance -Namespace root/CIMV2/Security/MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -Property ProtectionStatus -Filter "DriveLetter='$drive'" -ErrorAction Stop
            if ($null -eq $volume.ProtectionStatus) { return 'Unknown' }
            switch ($volume.ProtectionStatus) {
                0 { return 'Off' }
                1 { return 'On' }
                default { return 'Unknown' }
            }
        }
        'StoreSearch' {
            $folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Packages\Microsoft.WindowsStore_8wekyb3d8bbwe\LocalState'
            $acl = Get-Acl -LiteralPath $folder -ErrorAction Stop
            foreach ($rule in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
                if ($rule.AccessControlType -eq 'Deny' -and
                    ($rule.FileSystemRights -band [Security.AccessControl.FileSystemRights]::CreateFiles) -and
                    !($rule.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly)) {
                    return 'Present'
                }
            }
            return 'None'
        }
    }
}

function Get-EssentialReadings($Item) {
    function New-EssentialRow($Name, $State) {
        $value = if ($State -match '^Value:\d+$') { $State } else { "TweakReview$State" }
        @{ label="TweakEssentialField$Name"; value=$value }
    }
    $policy = 'HKLM\SOFTWARE\Policies\Microsoft\Windows'
    $control = 'HKLM\SYSTEM\CurrentControlSet\Control'
    switch ($Item) {
        { $_ -in 'RestorePoint','BitLocker','StoreSearch' } {
            try { $result = Get-EssentialSystemValue $Item } catch { $result = 'Unknown' }
            New-EssentialRow $Item $result
        }
        'ConsumerFeatures' {
            New-EssentialRow BlockOffers (Read-PreferenceValue "$policy\CloudContent" DisableWindowsConsumerFeatures)
        }
        'DeliveryOptimization' {
            New-EssentialRow Download (Read-PreferenceValue "$policy\DeliveryOptimization" DODownloadMode Download)
        }
        'Hibernation' {
            New-EssentialRow Hibernate (Read-PreferenceValue "$control\Power" HibernateEnabled)
            New-EssentialRow FastStartup (Read-PreferenceValue "$control\Session Manager\Power" HiberbootEnabled)
        }
        'CompanionApps' {
            New-EssentialRow BlockMetadata (Read-PreferenceValue "$policy\Device Metadata" PreventDeviceMetadataFromNetwork)
        }
        'StartLayout' {
            New-EssentialRow Override (Read-PreferenceValue "$control\FeatureManagement\Overrides\8\3036241548" EnabledState LegacyLayout)
        }
        'Wpbt' {
            New-EssentialRow BlockWpbt (Read-PreferenceValue "$control\Session Manager" DisableWpbtExecution)
        }
        'ServiceStartup' {
            Get-ServiceReviewRows
        }
        default { throw 'Unknown essential preference' }
    }
}

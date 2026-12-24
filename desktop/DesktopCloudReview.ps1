#requires -Version 5.1
# Return localized status keys only. Never inspect synced files or captured snapshots.
function Get-OneDriveProcessState {
    try {
        $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
        $processes = @(Get-CimInstance -ClassName Win32_Process -Property Name -Filter "Name='OneDrive.exe' AND SessionId=$session" -ErrorAction Stop)
        if ($processes.Count) { return 'Running' }
        return 'NotDetected'
    } catch { return 'Unknown' }
}

function Get-RecallFeatureState {
    try {
        $features = @(Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='Recall'" -Property InstallState -ErrorAction Stop)
        if (!$features.Count) { return 'NotDetected' }
        if ($features.Count -ne 1) { return 'Unknown' }
        switch ($features[0].InstallState) {
            1 { return 'On' }
            2 { return 'Off' }
            3 { return 'NotDetected' }
            default { return 'Unknown' }
        }
    } catch { return 'Unknown' }
}

function Get-CopilotStartupState {
    $family = 'Microsoft.Copilot_8wekyb3d8bbwe'
    $result = @{ package='Unknown'; task='Unknown' }
    try {
        $packages = @(Get-AppxPackage -Name Microsoft.Copilot -ErrorAction Stop | Where-Object PackageFamilyName -CEQ $family)
        if (!$packages.Count) { return @{package='Absent';task='NotDetected'} }
        if ($packages.Count -ne 1) { return $result }
        $result.package = 'Installed'
        $manifest = Get-AppxPackageManifest -Package $packages[0].PackageFullName -ErrorAction Stop
        $tasks = $manifest.SelectNodes("//*[local-name()='Extension' and @Category='windows.startupTask']/*[local-name()='StartupTask']")
        if (!$tasks.Count) { $result.task='NotDetected' }
        elseif ($tasks.Count -eq 1) {
            $taskId = $tasks[0].GetAttribute('TaskId')
            if ($taskId -cmatch '\A[A-Za-z0-9_.-]{1,128}\z' -and $taskId -notin '.','..') {
                $path = "HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\$family\$taskId"
                $result.task = Read-PreferenceValue $path State StartupTask
            }
        }
    } catch { $result.task='Unknown' }
    return $result
}

function Get-CloudReadings($ReviewId) {
    function CloudRow($Label,$State) { @{label="TweakCloud$Label";value="TweakReview$State"} }
    switch ($ReviewId) {
        OneDriveSync {
            CloudRow Process (Get-OneDriveProcessState)
            CloudRow SyncBlock (Read-PreferenceValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive' DisableFileSyncNGSC)
        }
        CopilotStartup {
            $copilot = Get-CopilotStartupState
            CloudRow CopilotPackage $copilot.package
            CloudRow CopilotTask $copilot.task
        }
        RecallSnapshots {
            $policy = 'SOFTWARE\Policies\Microsoft\Windows\WindowsAI'
            CloudRow RecallFeature (Get-RecallFeatureState)
            CloudRow RecallAllowed (Read-PreferenceValue "HKLM\$policy" AllowRecallEnablement)
            CloudRow DeviceBlock (Read-PreferenceValue "HKLM\$policy" DisableAIDataAnalysis)
            CloudRow AccountBlock (Read-PreferenceValue "HKCU\$policy" DisableAIDataAnalysis)
        }
        default { throw 'Unknown review.' }
    }
}

#requires -Version 5.1
Set-StrictMode -Version 2

function Get-BarqStartupReview {
    param(
        [string]$Source,[string]$Name,[string]$Executable,[string]$Command,[string]$Publisher,
        $AllowDemandStart,[string[]]$TriggerTypes,[bool]$TriggerDetailsKnown,
        [string]$WindowsDirectory = [Environment]::GetFolderPath('Windows')
    )

    $reasons = [Collections.Generic.List[string]]::new()
    $details = "$Name $Executable $Command $Publisher"
    $windows = $WindowsDirectory.TrimEnd('\') + '\'
    if ($Name -like '\Microsoft\Windows\*' -or
        ($Executable -and $Executable.StartsWith($windows,[StringComparison]::OrdinalIgnoreCase))) {
        $reasons.Add('WindowsComponent')
    }
    if ($details -match '(?i)(?:Windows Defender|WinDefend|MsMpEng|SecurityHealth|Anti.?Cheat|BattlEye|vgc(?:\.exe|\b)|vgk(?:\.sys|\b)|EasyAntiCheat|FACEIT|CrowdStrike|SentinelOne|Malwarebytes|Bitdefender|Kaspersky|ESET Security)') {
        $reasons.Add('SecurityOrAntiCheat')
    }
    if ($details -match '(?i)(?:Updater|UpdateOrchestrator|WindowsUpdate|WaaSMedic|\bwuauserv\b|LicenseManager|Software Protection|\bsppsvc\b|Licensing|\bClipSVC\b)') {
        $reasons.Add('UpdateOrLicensing')
    }
    if ($details -match '(?i)(?:\bNVIDIA\b|\bRadeon\b|\bRealtek\b|Synaptics|Nahimic|SteelSeries Sonar|Intel Driver|\bIntel\(R\).*Graphics|\bAMD\b.*(?:Audio|Software|Graphics))') {
        $reasons.Add('DriverOrDevice')
    }
    if ($details -match '(?i)(?:OneDrive|Dropbox|Google Drive|iCloud|Creative Cloud Sync|Syncthing|Nextcloud)') {
        $reasons.Add('SyncDependency')
    }
    if ($details -match '(?i)(?:Epic\s*Games|EpicOnlineServices|Fortnite)') { $reasons.Add('EpicOrFortnite') }
    $protection = if ($reasons.Count) {'Protected'} elseif (!$Executable -or !$Publisher) {'Unknown'} else {'ReviewOnly'}
    if (!$Executable) { $reasons.Add('UnresolvedExecutable') }
    if (!$Publisher) { $reasons.Add('PublisherUnknown') }
    if ($Source -eq 'Service') { $reasons.Add('ServiceChangesUnavailable') }

    $demand = 'NotApplicable'
    $triggerScope = 'NotApplicable'
    if ($Source -eq 'ScheduledTask') {
        $demand = if ($AllowDemandStart -isnot [bool]) {'Unknown'}
            elseif ($AllowDemandStart) {'Enabled'} else {'Disabled'}
        if ($demand -ne 'Disabled') { $reasons.Add('DemandStartNotVerifiedDisabled') }
        $triggerScope = if (!$TriggerDetailsKnown) {'Unknown'}
            elseif (!$TriggerTypes.Count) {'NoActiveTriggers'}
            elseif (@($TriggerTypes | Where-Object {$_ -notin 'MSFT_TaskLogonTrigger','MSFT_TaskBootTrigger'}).Count) {'OtherOrMixed'}
            else {'BootOrLogonOnly'}
        if ($triggerScope -ne 'BootOrLogonOnly') { $reasons.Add('TaskNotLimitedToBootOrLogon') }
    }
    [pscustomobject]@{
        protection=$protection; reasons=$reasons.ToArray(); demandStart=$demand; triggerScope=$triggerScope
        disposition='ReportOnly'
    }
}

Export-ModuleMember -Function Get-BarqStartupReview

# Data-driven registry tweaks. The host embeds this same file and runs it elevated for the Machine scope,
# so it must stay free of double quotes and must never load another file.
param(
    [ValidateSet('Inspect','Apply','Restore')][string]$Action = 'Inspect',
    [ValidateSet('Account','Machine')][string]$Scope = 'Account',
    [string]$Items,
    [string]$Sid
)
$ErrorActionPreference = 'Stop'
$policy = 'HKLM\SOFTWARE\Policies\Microsoft\Windows'
$control = 'HKLM\SYSTEM\CurrentControlSet\Control'
$services = 'HKLM\SYSTEM\CurrentControlSet\Services'
$edge = 'HKLM\SOFTWARE\Policies\Microsoft\Edge'
$brave = 'HKLM\SOFTWARE\Policies\BraveSoftware\Brave'
$user = 'HKCU\Software\Microsoft\Windows\CurrentVersion'
$content = $user + '\ContentDeliveryManager'
# Each row: path|value name|kind:data. HKSID is the signed-in account, written by the elevated run
# because Windows protects that account's Policies key.
$machineTweaks = [ordered]@{
    ActivityHistory = @(($policy+'\System|EnableActivityFeed|DWord:0'),($policy+'\System|PublishUserActivities|DWord:0'),($policy+'\System|UploadUserActivities|DWord:0'))
    LocationAccess = @('HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location|Value|String:Deny')
    OptionalDiagnostics = @(($policy+'\DataCollection|AllowTelemetry|DWord:0'),($policy+'\DataCollection|DoNotShowFeedbackNotifications|DWord:1'))
    TelemetryService = @(($services+'\DiagTrack|Start|DWord:4'))
    ConsumerFeatures = @(($policy+'\CloudContent|DisableWindowsConsumerFeatures|DWord:1'),($policy+'\CloudContent|DisableConsumerAccountStateContent|DWord:1'))
    DeliveryOptimization = @(($policy+'\DeliveryOptimization|DODownloadMode|DWord:0'))
    FastStartup = @(($control+'\Session Manager\Power|HiberbootEnabled|DWord:0'))
    AutoEncryption = @(($control+'\BitLocker|PreventDeviceEncryption|DWord:1'))
    AutoReboot = @(($policy+'\WindowsUpdate\AU|NoAutoRebootWithLoggedOnUsers|DWord:1'),($policy+'\WindowsUpdate\AU|AUOptions|DWord:4'))
    LongPaths = @(($control+'\FileSystem|LongPathsEnabled|DWord:1'))
    LogonVerbose = @('HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System|VerboseStatus|DWord:1')
    BsodVerbose = @(($control+'\CrashControl|DisplayParameters|DWord:1'),($control+'\CrashControl|DisableEmoticon|DWord:1'))
    LogonBlur = @(($policy+'\System|DisableAcrylicBackgroundOnLogon|DWord:1'))
    LockScreen = @(($policy+'\Personalization|NoLockScreen|DWord:1'))
    StartupNumLock = @('HKU\.DEFAULT\Control Panel\Keyboard|InitialKeyboardIndicators|String:2')
    SettingsHome = @('HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer|SettingsPageVisibility|String:hide:home')
    Wpbt = @(($control+'\Session Manager|DisableWpbtExecution|DWord:1'))
    CompanionApps = @(($policy+'\Device Metadata|PreventDeviceMetadataFromNetwork|DWord:1'))
    RecallSnapshots = @(($policy+'\WindowsAI|DisableAIDataAnalysis|DWord:1'),($policy+'\WindowsAI|AllowRecallEnablement|DWord:0'),($policy+'\WindowsAI|DisableClickToDo|DWord:1'))
    WidgetsButton = @('HKLM\SOFTWARE\Policies\Microsoft\Dsh|AllowNewsAndInterests|DWord:0')
    BackgroundApps = @(($policy+'\AppPrivacy|LetAppsRunInBackground|DWord:2'))
    HardwareUtc = @(($control+'\TimeZoneInformation|RealTimeIsUniversal|QWord:1'))
    StartBing = @('HKSID\Software\Policies\Microsoft\Windows\Explorer|DisableSearchBoxSuggestions|DWord:1','HKSID\Software\Microsoft\Windows\CurrentVersion\Search|BingSearchEnabled|DWord:0')
    EdgeStartupBoost = @(($edge+'|StartupBoostEnabled|DWord:0'))
    EdgeBackgroundApps = @(($edge+'|BackgroundModeEnabled|DWord:0'))
    EdgeFeed = @(($edge+'|NewTabPageContentEnabled|DWord:0'))
    EdgeDebloat = @(($edge+'|HideFirstRunExperience|DWord:1'),($edge+'|ShowRecommendationsEnabled|DWord:0'),($edge+'|EdgeShoppingAssistantEnabled|DWord:0'),($edge+'|SpotlightExperiencesAndRecommendationsEnabled|DWord:0'),($edge+'|DefaultBrowserSettingsCampaignEnabled|DWord:0'),($edge+'|ShowMicrosoftRewards|DWord:0'),($edge+'|PersonalizationReportingEnabled|DWord:0'))
    BraveBackgroundApps = @(($brave+'|BackgroundModeEnabled|DWord:0'))
    BraveDebloat = @(($brave+'|BraveRewardsDisabled|DWord:1'),($brave+'|BraveWalletDisabled|DWord:1'),($brave+'|BraveVPNDisabled|DWord:1'),($brave+'|BraveAIChatEnabled|DWord:0'),($brave+'|BraveNewsDisabled|DWord:1'),($brave+'|BraveTalkDisabled|DWord:1'))
    HagsOn = @(($control+'\GraphicsDrivers|HwSchMode|DWord:2'))
    PowerThrottling = @(($control+'\Power\PowerThrottling|PowerThrottlingOff|DWord:1'))
    TimerResolution = @(($control+'\Session Manager\kernel|GlobalTimerResolutionRequests|DWord:1'))
    Hvci = @(($control+'\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity|Enabled|DWord:0'))
}
# The elevated command leaves out everything between these two markers, because a command line has a length limit.
#region account
$accountTweaks = [ordered]@{
    AdvertisingId = @(($user+'\AdvertisingInfo|Enabled|DWord:0'))
    NewOutlook = @('HKCU\Software\Microsoft\Office\16.0\Outlook\Preferences|UseNewOutlook|DWord:0','HKCU\Software\Microsoft\Office\16.0\Outlook\Options\General|HideNewOutlookToggle|DWord:1')
    ClassicContextMenu = @('HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32||String:')
    WindowsSuggestions = @(($content+'|SubscribedContent-310093Enabled|DWord:0'),($content+'|SubscribedContent-338387Enabled|DWord:0'),($content+'|SubscribedContent-338388Enabled|DWord:0'),($content+'|SubscribedContent-338389Enabled|DWord:0'),($content+'|SystemPaneSuggestionsEnabled|DWord:0'),($content+'|SoftLandingEnabled|DWord:0'),($content+'|SilentInstalledAppsEnabled|DWord:0'),($content+'|PreInstalledAppsEnabled|DWord:0'),($content+'|OemPreInstalledAppsEnabled|DWord:0'),($content+'|RotatingLockScreenOverlayEnabled|DWord:0'),($user+'\UserProfileEngagement|ScoobeSystemSettingEnabled|DWord:0'),($user+'\Explorer\Advanced|ShowSyncProviderNotifications|DWord:0'),($user+'\Explorer\Advanced|Start_AccountNotifications|DWord:0'),($user+'\Notifications\Settings\Windows.SystemToast.Suggested|Enabled|DWord:0'))
    InputPrivacy = @('HKCU\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy|HasAccepted|DWord:0','HKCU\Software\Microsoft\Input\TIPC|Enabled|DWord:0','HKCU\Software\Microsoft\InputPersonalization|RestrictImplicitInkCollection|DWord:1','HKCU\Software\Microsoft\InputPersonalization|RestrictImplicitTextCollection|DWord:1','HKCU\Software\Microsoft\InputPersonalization\TrainedDataStore|HarvestContacts|DWord:0','HKCU\Software\Microsoft\Personalization\Settings|AcceptedPrivacyPolicy|DWord:0','HKCU\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod|DWord:0')
    PerformanceEffects = @(($user+'\Explorer\VisualEffects|VisualFXSetting|DWord:3'),'HKCU\Control Panel\Desktop\WindowMetrics|MinAnimate|String:0',($user+'\Explorer\Advanced|TaskbarAnimations|DWord:0'),($user+'\Explorer\Advanced|ListviewAlphaSelect|DWord:0'),($user+'\Themes\Personalize|EnableTransparency|DWord:0'))
    MenuDelay = @('HKCU\Control Panel\Desktop|MenuShowDelay|String:100')
    StartupDelay = @(($user+'\Explorer\Serialize|StartupDelayInMSec|DWord:0'),($user+'\Explorer\Serialize|WaitForIdleState|DWord:0'))
    KeyboardPopups = @('HKCU\Control Panel\Accessibility\StickyKeys|Flags|String:506','HKCU\Control Panel\Accessibility\Keyboard Response|Flags|String:122','HKCU\Control Panel\Accessibility\ToggleKeys|Flags|String:58')
    WindowedFlip = @('HKCU\Software\Microsoft\DirectX\UserGpuPreferences|DirectXUserGlobalSettings|Tokens:SwapEffectUpgradeEnable=1;VRROptimizeEnable=1')
    GameBarController = @('HKCU\Software\Microsoft\GameBar|UseNexusForGameBarEnabled|DWord:0')
}
#endregion account
# One service switch per thing the user can recognise. Names Windows does not have on this PC are left out.
# Microsoft marks every one of these as OK to disable for Windows 11 IoT Enterprise, except the four that carry a warning
# in the page: SysMain, WerSvc, TermService and RemoteRegistry.
$serviceTweaks = @{
    SvcPrinter='Spooler,PrintNotify'; SvcFax='Fax'; SvcScanner='stisvc'; SvcXboxLive='XblAuthManager,XblGameSave,XboxNetApiSvc'; SvcXboxPad='XboxGipSvc'
    SvcBluetooth='bthserv,BTAGService,BthAvctpSvc'; SvcPhone='PhoneSvc'; SvcHotspot='icssvc'; SvcNfc='SEMgrSvc'; SvcMediaShare='WMPNetworkSvc'
    SvcDiscovery='fdPHost,FDResPub,SSDPSRV,upnphost'; SvcOfflineFiles='CscService'; SvcRemote='TermService,RemoteRegistry'; SvcSearch='WSearch'
    SvcSysMain='SysMain'; SvcCompat='PcaSvc'; SvcLinks='TrkWks'; SvcLocation='lfsvc'; SvcMaps='MapsBroker'; SvcSensors='SensorService,SensrSvc,SensorDataService'
    SvcBiometric='WbioSrvc'; SvcSmartCard='SCardSvr,ScDeviceEnum'; SvcErrorReport='WerSvc'; SvcInsider='wisvc'; SvcRetail='RetailDemo'; SvcFamily='WpcMonSvc'; SvcWallet='WalletService'
}
# Scheduled tasks use the same records. Their one value is on or off.
$taskTweaks = @{
    TaskCeip='Customer Experience Improvement Program\Consolidator,Customer Experience Improvement Program\UsbCeip'
    TaskAppraiser='Application Experience\Microsoft Compatibility Appraiser,Application Experience\Microsoft Compatibility Appraiser Exp,Application Experience\ProgramDataUpdater'
    TaskDisk='DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector,Autochk\Proxy'; TaskFeedback='Feedback\Siuf\DmClient,Feedback\Siuf\DmClientOnScenarioDownload'
    TaskErrors='Windows Error Reporting\QueueReporting'; TaskMaps='Maps\MapsToastTask,Maps\MapsUpdateTask'; TaskFamily='Shell\FamilySafetyMonitor,Shell\FamilySafetyRefreshTask'
    TaskMedia='Windows Media Sharing\UpdateLibrary'; TaskXbox='..\XblGameSave\XblGameSaveTask'
    TaskOffice='..\Office\OfficeTelemetryAgentLogOn2016,..\Office\OfficeTelemetryAgentFallBack2016,..\Office\Office Performance Monitor'
}
# One string can hold several Windows settings, such as Auto HDR. Only the named tokens change.
function Resolve-After($After,$Before) {
    if (!$After.StartsWith('Tokens:')) { return $After }
    $parts = @(if ($Before.StartsWith('String:')) { $Before.Substring(7).Split(';') | Where-Object { $_ } })
    $same = $true
    foreach ($token in $After.Substring(7).Split(';')) {
        $name = $token.Split('=')[0] + '='
        if ($parts -ccontains $token) { continue }
        $same = $false
        $parts = @($parts | Where-Object { !$_.StartsWith($name,[StringComparison]::OrdinalIgnoreCase) }) + $token
    }
    if ($same) { $Before } else { 'String:' + ($parts -join ';') + ';' }
}
# These never replace a value another tool or administrator already stored.
$absentOnly = 'AutoReboot','SettingsHome'
# These describe an existing Windows component, so a missing key means the tweak does not apply.
$needsKey = @{ TelemetryService=($services+'\DiagTrack'); LocationAccess='HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' }

# Rows that only polish the result. The tweak already counts as done without them.
$extras = @{ OptionalDiagnostics=@(1); BsodVerbose=@(1); PerformanceEffects=@(3); WindowsSuggestions=@(13); StartupDelay=@(1); RecallSnapshots=@(1); ActivityHistory=@(1,2); StartBing=@(1) }
# Other places where Windows, another tool or the user can reach the same result. Any one of them is enough.
$otherWays = @{
    AdvertisingId = @(($policy+'\AdvertisingInfo|DisabledByGroupPolicy|DWord:1'))
    ConsumerFeatures = @('HKSID\Software\Policies\Microsoft\Windows\CloudContent|DisableWindowsSpotlightFeatures|DWord:1')
    CompanionApps = @('HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata|PreventDeviceMetadataFromNetwork|DWord:1')
    BackgroundApps = @('HKSID\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications|GlobalUserDisabled|DWord:1')
    FastStartup = @(($control+'\Power|HibernateEnabled|DWord:0'))
    AutoReboot = @(($policy+'\WindowsUpdate\AU|NoAutoUpdate|DWord:1'))
    OptionalDiagnostics = @(($policy+'\DataCollection|AllowTelemetry|DWord:1'))
    LocationAccess = @(($policy+'\LocationAndSensors|DisableLocation|DWord:1'))
    DeliveryOptimization = @(($policy+'\DeliveryOptimization|DODownloadMode|DWord:99'),($policy+'\DeliveryOptimization|DODownloadMode|DWord:100'))
    StartBing = @(($policy+'\Explorer|DisableSearchBoxSuggestions|DWord:1'))
}

$tweaks = if ($Scope -eq 'Machine') { $machineTweaks } else { $accountTweaks }
$ownSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
if (!$Sid) { $Sid = $ownSid }
if ($Sid -notmatch '^S-1-(5-21|12-1)-[0-9-]{5,80}$') { throw 'Unexpected account identifier.' }
$recordKey = if ($Scope -eq 'Machine') { 'HKLM\SOFTWARE\Barq\TweakRecovery' } else { 'HKCU\Software\Barq\TweakRecovery' }
$undoFolder = if ($Scope -eq 'Machine') { Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Barq Recovery' }
    else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\TweakRecovery' }
$quote = [string][char]34

function Resolve-TweakPath($Path) {
    if ($Path.StartsWith('HKSID\')) { return 'HKU\' + $Sid + $Path.Substring(5) }
    $Path
}
function Open-TweakTask($Path) {
    if (!$script:scheduler) { $script:scheduler = New-Object -ComObject Schedule.Service; $script:scheduler.Connect() }
    $full = $Path.Substring(4)
    $cut = $full.LastIndexOf('\')
    try { $script:scheduler.GetFolder($full.Substring(0,$cut)).GetTask($full.Substring($cut+1)) } catch { $null }
}
function Open-TweakKey($Path,[switch]$Write) {
    $hive,$rest = $Path.Split('\',2)
    $root = switch ($hive) {
        'HKLM' { [Microsoft.Win32.Registry]::LocalMachine }
        'HKCU' { [Microsoft.Win32.Registry]::CurrentUser }
        'HKU' { [Microsoft.Win32.Registry]::Users }
        default { throw 'Unknown hive' }
    }
    if ($Write) { $root.CreateSubKey($rest) } else { $root.OpenSubKey($rest,$false) }
}
# Canonical text form keeps the original type and an absent value distinguishable.
function Read-TweakValue($Path,$Name) {
    if ($Path.StartsWith('TASK\')) {
        $task = Open-TweakTask $Path
        if (!$task) { return 'absent' }
        return $(if ($task.Enabled) { 'String:On' } else { 'String:Off' })
    }
    $key = Open-TweakKey $Path
    if (!$key) { return 'absent' }
    try {
        if ($key.GetValueNames() -notcontains $Name) { return 'absent' }
        $kind = [string]$key.GetValueKind($Name)
        $data = $key.GetValue($Name,$null,'DoNotExpandEnvironmentNames')
        if ($kind -eq 'Binary') { return 'Binary:' + [BitConverter]::ToString($data).Replace('-','') }
        if ($kind -notin 'DWord','QWord','String','ExpandString') { return 'unsupported' }
        return $kind + ':' + [string]$data
    } finally { $key.Dispose() }
}
function Write-TweakValue($Path,$Name,$State) {
    if ($Path.StartsWith('TASK\')) { (Open-TweakTask $Path).Enabled = $State -ceq 'String:On' }
    elseif ($State -eq 'absent') {
        if ((Read-TweakValue $Path $Name) -ne 'absent') {
            $key = Open-TweakKey $Path -Write
            try { $key.DeleteValue($Name,$false) } finally { $key.Dispose() }
        }
    } else {
        $kind,$data = $State.Split(':',2)
        $value = switch ($kind) {
            'DWord' { [int]$data }
            'QWord' { [long]$data }
            'Binary' { ,[byte[]]@(for ($i=0; $i -lt $data.Length; $i+=2) { [Convert]::ToByte($data.Substring($i,2),16) }) }
            default { $data }
        }
        $key = Open-TweakKey $Path -Write
        try { $key.SetValue($Name,$value,$kind) } finally { $key.Dispose() }
    }
    if ((Read-TweakValue $Path $Name) -cne $State) { throw 'Verification failed' }
}
function Get-MissingKeys($Path) {
    $missing = @()
    if ($Path.StartsWith('TASK\')) { return $missing }
    while ($Path.Contains('\')) {
        $key = Open-TweakKey $Path
        if ($key) { $key.Dispose(); break }
        $missing += $Path
        $Path = $Path.Substring(0,$Path.LastIndexOf('\'))
    }
    $missing
}
# Several tweaks can share a key that Barq created. Each one records it, so the last undo removes it.
function Get-SharedKeys($Paths) {
    $key = Open-TweakKey $recordKey
    if (!$key) { return }
    try { $saved = @($key.GetValueNames() | ForEach-Object { [string]$key.GetValue($_) }) } finally { $key.Dispose() }
    foreach ($text in $saved) {
        try { $keys = @(($text | ConvertFrom-Json).created) } catch { continue }
        foreach ($shared in $keys) {
            if ($shared -and @($Paths | Where-Object { $_ -ceq $shared -or $_.StartsWith($shared+'\',[StringComparison]::Ordinal) }).Count) { $shared }
        }
    }
}
function Remove-EmptyKeys($Paths) {
    foreach ($path in @($Paths | Sort-Object Length -Descending -Unique)) {
        $key = Open-TweakKey $path
        if (!$key) { continue }
        try { $empty = !$key.ValueCount -and !$key.SubKeyCount } finally { $key.Dispose() }
        if (!$empty) { continue }
        $cut = $path.LastIndexOf('\')
        $parent = Open-TweakKey $path.Substring(0,$cut) -Write
        try { $parent.DeleteSubKey($path.Substring($cut+1),$false) } finally { $parent.Dispose() }
    }
}
function Get-RecordName($Id) {
    if (($tweaks[$Id] -join '').Contains('HKSID\')) { return $Id + '-' + $Sid }
    $Id
}
function Read-TweakRecord($Id) {
    $text = Read-TweakValue $recordKey (Get-RecordName $Id)
    if ($text -eq 'absent') { return $null }
    if (!$text.StartsWith('String:')) { throw 'Invalid recovery record' }
    $record = $text.Substring(7) | ConvertFrom-Json
    $rows = @($tweaks[$Id])
    if ($record.schema -ne 1 -or $record.id -cne $Id -or @($record.items).Count -ne $rows.Count) { throw 'Invalid recovery record' }
    for ($i=0; $i -lt $rows.Count; $i++) {
        $path,$name,$after = $rows[$i].Split('|')
        $item = @($record.items)[$i]
        if ($item.path -cne (Resolve-TweakPath $path) -or $item.name -cne $name -or $item.before -isnot [string] -or
            $item.after -cne (Resolve-After $after $item.before) -or $item.before -notmatch '^(absent$|(DWord|QWord):-?\d+$|Binary:[0-9A-F]*$|(Expand)?String:)') { throw 'Invalid recovery record' }
    }
    foreach ($key in @($record.created)) {
        if (!@($record.items | Where-Object { $_.path -ceq $key -or $_.path.StartsWith($key+'\',[StringComparison]::Ordinal) }).Count) { throw 'Invalid recovery record' }
    }
    $record
}
# Registry files cannot switch a task, so tasks get a command file with the same job.
function Get-UndoFile($Id) { Join-Path $undoFolder ((Get-RecordName $Id) + $(if ($Id -in $taskTweaks.Keys) { '.cmd' } else { '.reg' })) }
function ConvertTo-UndoText($Id,$Record) {
    if ($Id -in $taskTweaks.Keys) {
        $lines = @('@echo off',('rem Barq undo: ' + $Id + '. Run as administrator.')) + @($Record.items | Where-Object { $_.before -ceq 'String:On' } | ForEach-Object { 'schtasks /Change /ENABLE /TN ' + $quote + $_.path.Substring(4) + $quote + ' || exit /b 1' })
        return ($lines + ('reg delete ' + $quote + 'HKLM\SOFTWARE\Barq\TweakRecovery' + $quote + ' /v ' + $Id + ' /f') + '') -join [Environment]::NewLine
    }
    $full = @{HKLM='HKEY_LOCAL_MACHINE';HKCU='HKEY_CURRENT_USER';HKU='HKEY_USERS'}
    $expand = { param($path) $hive,$rest = $path.Split('\',2); $full[$hive] + '\' + $rest }
    $lines = @('Windows Registry Editor Version 5.00','',('; Barq undo: ' + $Id))
    foreach ($item in $Record.items) {
        $lines += '', ('[' + (& $expand $item.path) + ']')
        $name = if ($item.name) { $quote + $item.name + $quote } else { '@' }
        $kind,$data = $item.before.Split(':',2)
        $lines += $name + '=' + $(switch ($kind) {
            'absent' { '-' }
            'DWord' { 'dword:{0:x8}' -f [int]$data }
            'QWord' { 'hex(b):' + ([BitConverter]::ToString([BitConverter]::GetBytes([long]$data)).Replace('-',',').ToLower()) }
            'Binary' { 'hex:' + (($data -replace '(..)(?!$)','$1,').ToLower()) }
            'ExpandString' { 'hex(2):' + ([BitConverter]::ToString([Text.Encoding]::Unicode.GetBytes($data + [char]0)).Replace('-',',').ToLower()) }
            default { $quote + $data.Replace('\','\\').Replace($quote,'\' + $quote) + $quote }
        })
    }
    foreach ($key in @($Record.created | Where-Object { $_ -match '\\CLSID\\\{[^\\]+\}$' })) { $lines += '', ('[-' + (& $expand $key) + ']') }
    $lines += '', ('[' + (& $expand $recordKey) + ']'), ($quote + (Get-RecordName $Id) + $quote + '=-'), ''
    $lines -join [Environment]::NewLine
}
function Test-SameValue($Path,$Name,$Wanted) {
    # A number means the same thing whether it was saved as DWord or QWord.
    try { ((Read-TweakValue (Resolve-TweakPath $Path) $Name) -replace '^QWord:','DWord:') -ceq ($Wanted -replace '^QWord:','DWord:') } catch { $false }
}
function Test-TweakDone($Id,$Rows) {
    $left = @(for ($i=0; $i -lt $Rows.Count; $i++) {
        if ($i -in $extras[$Id] -or (Test-SameValue $Rows[$i].path $Rows[$i].name $Rows[$i].after)) { continue }
        # Edge and Brave read the same policy from the account as well.
        if ($Id -match '^(Edge|Brave)' -and (Test-SameValue $Rows[$i].path.Replace('HKLM\','HKSID\') $Rows[$i].name $Rows[$i].after)) { continue }
        $i
    })
    if (!$left.Count) { return $true }
    foreach ($way in $otherWays[$Id]) { $path,$name,$wanted = $way.Split('|'); if (Test-SameValue $path $name $wanted) { return $true } }
    $first = $Rows[0].before
    switch ($Id) {
        # The list can hide many pages at once.
        'SettingsHome' { $first -match '^String:hide:(.*;)?home(;|$)' }
        # Windows asks first in modes 2 and 3, so it cannot restart by surprise either.
        'AutoReboot' { $first -ceq 'DWord:1' -and $Rows[1].before -match '^DWord:[234]$' }
        # Bit 2 is Num Lock. The other bits belong to Windows.
        'StartupNumLock' { $first -match '^String:(\d{1,10})$' -and ([long]$Matches[1] -band 2) }
        # Click to Do reached 24H2 with revision 3915. Older revisions have nothing to turn off.
        'RecallSnapshots' {
            $build = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
            $first -ceq 'DWord:1' -and [int]$build.CurrentBuild -le 26100 -and $build.UBR -lt 3915
        }
        # Windows writes this value when it turns the protection on. The running state settles an absent one.
        'Hvci' {
            if ($first -ceq 'absent') {
                try { 2 -notin @((Get-CimInstance -Namespace root/Microsoft/Windows/DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction Stop).SecurityServicesRunning) } catch { $false }
            }
        }
    }
}
# These answers depend on the signed-in account, so only the preview uses them.
function Get-BrowserBlock($Id) {
    $vendor = if ($Id -like 'Edge*') { 'Microsoft\Edge' } elseif ($Id -like 'Brave*') { 'BraveSoftware\Brave-Browser' } else { return }
    $file = $vendor + '\Application\' + $(if ($Id -like 'Edge*') {'msedge.exe'} else {'brave.exe'})
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    if (!@([Environment]::GetFolderPath('ProgramFilesX86'),[Environment]::GetFolderPath('ProgramFiles'),$local | Where-Object { [IO.File]::Exists((Join-Path $_ $file)) }).Count) { return 'TweakNotInstalled' }
    if ($Id -notlike '*BackgroundApps') { return }
    try {
        $saved = [IO.File]::ReadAllText((Join-Path $local ($vendor + '\User Data\Local State'))) | ConvertFrom-Json
        if ($saved.background_mode.enabled -eq $false) { 'TweakAlreadyApplied' }
    } catch { $null = $_ }
}
function Get-TweakBlock($Id,$States) {
    if (!$tweaks[$Id].Count) { return 'TweakComponentMissing' }
    if ($Id -eq 'Hvci') {
        $guard = @(Get-Service -Name vgc,vgk,faceit,FACEITService -ErrorAction SilentlyContinue)
        if ($guard.Count) { return 'TweakAntiCheat' }
        if ((Read-TweakValue ($control+'\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity') Locked) -eq 'DWord:1') { return 'TweakShellManaged' }
    }
    if ($needsKey.ContainsKey($Id)) {
        $key = Open-TweakKey $needsKey[$Id]
        if (!$key) { return 'TweakComponentMissing' }
        $key.Dispose()
    }
    # Without this value the driver does not offer hardware scheduling.
    if ($Id -eq 'HagsOn' -and $States[0] -eq 'absent') { return 'TweakComponentMissing' }
    if ($Id -eq 'KeyboardPopups') {
        # Bit 1 means the feature itself is in use. Bit 4 is the keyboard shortcut that opens the window.
        $flags = @($States | ForEach-Object { if ($_ -match '^(String|DWord):(\d{1,6})$') { [int]$Matches[2] } else { 4 } })
        if (@($flags | Where-Object { $_ -band 1 }).Count) { return 'TweakAccessibilityInUse' }
        if (!@($flags | Where-Object { $_ -band 4 }).Count) { return 'TweakAlreadyApplied' }
    }
    # A shorter delay than ours is already faster. Applying would slow it down.
    if ($Id -eq 'MenuDelay' -and $States[0] -match '^String:\d{1,2}$') { return 'TweakAlreadyApplied' }
    if ($States -contains 'unsupported') { return 'TweakShellManaged' }
    if ($Id -in $absentOnly -and @($States | Where-Object { $_ -ne 'absent' }).Count) { return 'TweakShellManaged' }
}
function Get-TweakPreview($Id) {
    $rows = @(foreach ($row in $tweaks[$Id]) {
        $path,$name,$after = $row.Split('|')
        $path = Resolve-TweakPath $path
        $before = Read-TweakValue $path $name
        [pscustomobject]@{path=$path;name=$name;before=$before;after=(Resolve-After $after $before)}
    })
    $done = @($rows | Where-Object { $_.before -ceq $_.after }).Count
    $current = if (!$rows.Count) { 'TweakStateOff' } elseif ($done -eq $rows.Count) { 'TweakStateOn' } elseif ($done) { 'TweakStatePartial' } else { 'TweakStateOff' }
    $reason = $null
    $restore = $false
    $options = @()
    $saved = (Read-TweakValue $recordKey (Get-RecordName $Id)) -ne 'absent'
    if ($saved) {
        try {
            $record = Read-TweakRecord $Id
            $restore = $true
            for ($i=0; $i -lt $rows.Count; $i++) {
                if ($rows[$i].before -cnotin $record.items[$i].before,$record.items[$i].after) { $restore = $false }
            }
            if (!$restore) { $reason = 'TweakExternalChange' }
        } catch { $reason = 'TweakShellInvalid' }
    } elseif ($current -eq 'TweakStateOn') { $reason = 'TweakAlreadyApplied' }
    else {
        $reason = if ($rows.Count -and (Test-TweakDone $Id $rows)) { 'TweakAlreadyApplied' } else { Get-TweakBlock $Id @($rows.before) }
        if ($Action -eq 'Inspect') { $browser = Get-BrowserBlock $Id; if ($browser) { $reason = $browser } }
        if ($reason -eq 'TweakAlreadyApplied') { $current = 'TweakStateOn' }
        if (!$reason) { $options = @(@{value='On';label='TweakStateOn'}) }
    }
    $serial = ConvertTo-Json -Compress -InputObject @($Id,$Sid,(Read-TweakValue $recordKey (Get-RecordName $Id)),@($rows | ForEach-Object { $_.path+'|'+$_.name+'|'+$_.before }))
    $hash = [Security.Cryptography.SHA256]::Create()
    try { $token = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($serial))).Replace('-','') } finally { $hash.Dispose() }
    @{ current=$current; original=$(if ($saved) {'TweakStateOriginal'} else {$null}); token=$token; options=$options; canRestore=$restore
        hasRecovery=$saved; reason=$(if ($reason) {$reason} else {$null}); context=$null; recovery=(Get-UndoFile $Id); changes=$rows }
}
function Set-Tweak($Id,$Expected) {
    $preview = Get-TweakPreview $Id
    if ($Expected -cne $preview.token) { throw 'State changed since the preview' }
    $undo = $preview.recovery
    $restoring = $Action -eq 'Restore'
    if ($restoring) {
        if (!$preview.canRestore) { throw 'Restore unavailable' }
        $record = Read-TweakRecord $Id
        $plan = @(for ($i=0; $i -lt $preview.changes.Count; $i++) {
            [pscustomobject]@{path=$preview.changes[$i].path;name=$preview.changes[$i].name;before=$preview.changes[$i].before;after=$record.items[$i].before}
        })
    } else {
        if (!$preview.options.Count) { throw 'Apply unavailable' }
        $plan = $preview.changes
        $created = @(@($plan | ForEach-Object { Get-MissingKeys $_.path }) + @(Get-SharedKeys @($plan.path)) | Sort-Object -Unique)
        $record = [pscustomobject]@{schema=1;id=$Id;time=[DateTime]::UtcNow.ToString('s');items=$plan;created=$created}
        $null = [IO.Directory]::CreateDirectory($undoFolder)
        [IO.File]::WriteAllText($undo,(ConvertTo-UndoText $Id $record),$(if ($Id -in $taskTweaks.Keys) { [Text.Encoding]::ASCII } else { [Text.Encoding]::Unicode }))
        Write-TweakValue $recordKey (Get-RecordName $Id) ('String:' + (ConvertTo-Json $record -Depth 5 -Compress))
        $null = Read-TweakRecord $Id
    }
    $written = @()
    try {
        foreach ($row in $plan) {
            if ($row.before -ceq $row.after) { continue }
            if ((Read-TweakValue $row.path $row.name) -cne $row.before) { throw 'External change detected' }
            $written += $row
            Write-TweakValue $row.path $row.name $row.after
        }
    } catch {
        foreach ($row in $written) { try { Write-TweakValue $row.path $row.name $row.before } catch { $null = $_ } }
        # A failed apply that was fully rolled back must not leave a record that claims a change.
        if (!$restoring -and !@($plan | Where-Object { (Read-TweakValue $_.path $_.name) -cne $_.before }).Count) {
            Remove-EmptyKeys $created
            Write-TweakValue $recordKey (Get-RecordName $Id) 'absent'
            [IO.File]::Delete($undo)
        }
        throw
    }
    if ($restoring) {
        Remove-EmptyKeys $record.created
        Write-TweakValue $recordKey (Get-RecordName $Id) 'absent'
        [IO.File]::Delete($undo)
    }
}

# A saved record names its own rows. Without one, only what exists on this PC is offered.
function Resolve-DynamicTweak($Id) {
    $names = if ($Id -in $serviceTweaks.Keys) { @($serviceTweaks[$Id].Split(',') | ForEach-Object { $services + '\' + $_ + '|Start|DWord:4' }) }
        else { @($taskTweaks[$Id].Split(',') | ForEach-Object { 'TASK' + ('\Microsoft\Windows\' + $_).Replace('\Windows\..','') + '|Enabled|String:Off' }) }
    $saved = $null
    $text = Read-TweakValue $recordKey $Id
    if ($text.StartsWith('String:')) { try { $saved = @(($text.Substring(7) | ConvertFrom-Json).items | ForEach-Object { $_.path }) } catch { $saved = $null } }
    @($names | Where-Object {
        $path,$name,$null = $_.Split('|')
        if ($saved) { $path -cin $saved } else { (Read-TweakValue $path $name) -ne 'absent' }
    })
}
if ($Scope -eq 'Machine') {
    $asked = @(if ($Items) { $Items.Split(',') | ForEach-Object { $_.Split(':')[0] } })
    foreach ($id in @($serviceTweaks.Keys) + @($taskTweaks.Keys)) {
        if (!$asked.Count -or $id -in $asked) { $tweaks[$id] = @(Resolve-DynamicTweak $id) }
    }
}

if ($Action -eq 'Inspect') {
    $result = [ordered]@{}
    foreach ($id in $(if ($Items) { $Items.Split(',') } else { @($tweaks.Keys) })) {
        if (!$tweaks.Contains($id)) { throw 'Unknown tweak' }
        $result[$id] = try { Get-TweakPreview $id } catch { @{current='TweakUnknownState';options=@();token=$null;canRestore=$false;hasRecovery=$false;reason='TweakError';recovery=$null;changes=@()} }
    }
    return $result
}
$failed = $false
$result = [ordered]@{}
foreach ($pair in $Items.Split(',')) {
    $id,$expected = $pair.Split(':')
    if (!$tweaks.Contains($id) -or $expected -cnotmatch '^[A-F0-9]{64}$') { throw 'Invalid request' }
    try { Set-Tweak $id $expected; $result[$id] = 'ok' }
    catch { $failed = $true; $result[$id] = 'failed'; [Console]::Error.WriteLine($id + ': ' + $_.Exception.Message) }
}
if ($Scope -eq 'Machine') { if ($failed) { exit 1 }; exit 0 }
$result

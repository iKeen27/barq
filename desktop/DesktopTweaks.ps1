#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Catalog','RecoverySelection','States','Group','Inspect','Apply','Restore')][string]$Action,
    [ValidatePattern('^[A-Za-z][A-Za-z0-9]{0,31}$')][string]$Id,
    [ValidatePattern('^[a-zA-Z0-9]{1,24}$')][string]$Choice,
    [ValidatePattern('^[A-F0-9]{64}$')][string]$Expected,
    # States: comma-separated tweak IDs. Group: account-scope Id:Token pairs.
    [ValidatePattern('^[A-Za-z0-9:,]{1,8000}$')][string]$Items,
    [ValidateSet('Apply','Restore')][string]$Mode
)

$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$personalization = @(
    @{ Id='BsodVerbose'; Page='PreferenceReview'; Aliases='bsod verbose mode stop code bug check'; Scope='TweakDevice' }
    @{ Id='LongPaths'; Page='PreferenceReview'; Aliases='enable long paths win32 260'; Scope='TweakDevice' }
    @{ Id='LockScreen'; Page='PreferenceReview'; Aliases='disable lock screen sign in'; Scope='TweakDevice' }
    @{ Id='LogonBlur'; Page='PreferenceReview'; Aliases='logon screen acrylic blur'; Scope='TweakDevice' }
    @{ Id='LogonVerbose'; Page='PreferenceReview'; Aliases='logon verbose mode status messages'; Scope='TweakDevice' }
    @{ Id='NewOutlook'; Page='PreferenceReview'; Aliases='microsoft outlook new version classic'; Scope='TweakAccount' }
    @{ Id='StartupNumLock'; Page='PreferenceReview'; Aliases='num lock on startup keypad'; Scope='TweakDevice' }
    @{ Id='S0Network'; Page='PreferenceReview'; Aliases='s0 sleep network connectivity modern standby'; Scope='TweakDevice' }
    @{ Id='S3Sleep'; Page='PreferenceReview'; Aliases='s3 sleep standby'; Scope='TweakDevice' }
    @{ Id='SettingsHome'; Page='PreferenceReview'; Aliases='settings home page visibility'; Scope='TweakDevice' }
    @{ Id='StartBing'; Page='PreferenceReview'; Aliases='start menu bing search web suggestions'; Scope='TweakAccount' }
    @{ Id='WindowsColors'; Page='Colors'; Aliases='dark theme light mode custom apps فاتح داكن ألوان التطبيقات' }
    @{ Id='ExplorerExtensions'; Page='Explorer'; Aliases='file name extensions file types' }
    @{ Id='ExplorerHiddenItems'; Page='Explorer'; Aliases='hidden files hidden folders' }
    @{ Id='TaskbarAlignment'; Page='Taskbar'; Aliases='taskbar centered icons left' }
    @{ Id='TaskView'; Page='Taskbar'; Aliases='task view virtual desktops' }
    @{ Id='EndTask'; Page='Developers'; Aliases='end task right click taskbar' }
    @{ Id='WidgetsButton'; Page='Taskbar'; Read='TaskbarDa'; Aliases='widgets taskbar' }
    @{ Id='AlwaysShowScrollbars'; Page='VisualEffects'; Aliases='always show scrollbars accessibility' }
    @{ Id='StartRecommendations'; Page='Start'; Aliases='start menu recommendations suggestions' }
    @{ Id='StickyKeys'; Page='Keyboard'; Aliases='sticky keys keyboard accessibility' }
    @{ Id='BatteryPercentage'; Page='Power'; Aliases='battery percentage system tray' }
    @{ Id='TaskbarSearch'; Page='Taskbar'; Aliases='taskbar search box icon' }
    @{ Id='WindowSnapping'; Page='Multitasking'; Aliases='window snapping snap windows snap layouts' }
)
$privacy = @(
    @{ Id='ActivityHistory'; Page='PrivacyReview'; Destination='ActivityHistory'; Aliases='activity history timeline local activity'; Scope='TweakDevice' }
    @{ Id='LocationAccess'; Page='PrivacyReview'; Destination='LocationPrivacy'; Aliases='location services tracking app permissions GPS'; Scope='TweakAdvancedBothScopes' }
    @{ Id='OptionalDiagnostics'; Page='PrivacyReview'; Destination='DiagnosticsPrivacy'; Aliases='optional diagnostic data diagnostics telemetry feedback'; Scope='TweakDevice' }
    @{ Id='PersonalizedOffers'; Page='PrivacyGeneral'; Aliases='personalized personalised offers tailored experiences ads tips' }
    @{ Id='AdvertisingId'; Page='PrivacyReview'; Destination='PrivacyGeneral'; Aliases='advertising ID ad identifier personalized ads'; Scope='TweakAdvancedBothScopes' }
    @{ Id='AppLaunchTracking'; Page='PrivacyGeneral'; Aliases='app launch tracking start and search personalization most used apps' }
    @{ Id='SettingsSuggestedContent'; Page='PrivacyGeneral'; Aliases='settings suggested content recommendations offers' }
)
$maintenance = @(
    @{ Id='TemporaryFiles'; Page='TempPreview'; Aliases='temp files cleanup preview' }
    @{ Id='StorageSense'; Page='StorageSense'; Aliases='automatic periodic disk cleanup' }
    @{ Id='CleanupRecommendations'; Page='CleanupRecommendations'; Aliases='disk cleanup storage review'; Scope='TweakDevice' }
)
$advanced = @(
    @{ Id='ExplorerHome'; Page='Explorer'; Aliases='file explorer home and gallery disable navigation pane' }
    @{ Id='ExplorerGallery'; Page='Explorer'; Aliases='file explorer home and gallery disable navigation pane' }
    @{ Id='ShutUp10'; Page='ShutUpPublisher'; Aliases='O&O ShutUp10++ run privacy oo software shut up 10'; Scope='TweakPublisherScope' }
    @{ Id='BackgroundApps'; Scope='TweakAdvancedBothScopes'; Page='AdvancedReview'; Destination='InstalledApps'; Aliases='background app permissions notifications تطبيقات الخلفية' }
    @{ Id='ClassicContextMenu'; Page='AdvancedReview'; Destination='Explorer'; Aliases='right click show more options كليك يمين القائمة الكلاسيكية' }
    @{ Id='PerformanceEffects'; Page='AdvancedReview'; Destination='PerformanceOptions'; Aliases='visual effects best performance animations font smoothing المؤثرات البصرية' }
    @{ Id='SearchIndexing'; Page='AdvancedReview'; Destination='IndexingOptions'; Aliases='windows search indexed locations exclusions فهرسة البحث'; Scope='TweakDevice' }
    @{ Id='ExplorerStartup'; Page='FolderOptions'; Aliases='file explorer home this pc recent frequent folders مستكشف الملفات' }
)
$preferences = @(
    @{ Id='EdgeStartupBoost'; Page='AppReview'; Aliases='microsoft edge debloat startup boost prelaunch'; Scope='TweakAdvancedBothScopes' }
    @{ Id='EdgeBackgroundApps'; Page='AppReview'; Aliases='microsoft edge debloat background apps extensions closed'; Scope='TweakAdvancedBothScopes' }
    @{ Id='BraveBackgroundApps'; Page='AppReview'; Aliases='brave browser debloat background apps extensions closed'; Scope='TweakAdvancedBothScopes' }
    @{ Id='EdgeFeed'; Page='AppReview'; Aliases='microsoft edge debloat news new tab feed' }
    @{ Id='BraveBackground'; Page='AppReview'; Aliases='brave browser debloat sponsored images ads background' }
    @{ Id='OneDriveSync'; Page='CloudReview'; Destination='Explorer'; Aliases='onedrive files on demand sync pause cloud'; Scope='TweakAdvancedBothScopes' }
    @{ Id='CopilotStartup'; Page='CloudReview'; Destination='StartupApps'; Aliases='copilot startup sign in windows ai' }
    @{ Id='RecallSnapshots'; Page='CloudReview'; Destination='RecallPrivacy'; Aliases='recall privacy snapshots windows ai'; Scope='TweakAdvancedBothScopes' }
)
$removals = @(
    @{ Id='AppxRemoval'; Page='PackageReview'; Destination='InstalledApps'; Aliases='AppX removal uninstall MSIX store packages إزالة تطبيقات المتجر' }
    @{ Id='WidgetsPackage'; Page='PackageReview'; Destination='InstalledApps'; Aliases='widgets remove windows web experience pack أدوات' }
    @{ Id='RemoveEdge'; Page='AppReview'; Aliases='uninstall edge browser حذف'; Scope='TweakDevice' }
    @{ Id='RemoveOneDrive'; Page='AppReview'; Aliases='uninstall onedrive حذف'; Scope='TweakDevice' }
    @{ Id='RemoveCopilot'; Page='AppReview'; Aliases='uninstall microsoft copilot windows ai disable and remove حذف' }
    @{ Id='RemoveRecall'; Page='AppReview'; Aliases='uninstall recall optional feature windows ai disable and remove حذف'; Scope='TweakDevice' }
)
$essential = @(
    @{ Id='RestorePoint'; Page='EssentialReview'; Aliases='create system protection restore point'; Scope='TweakDevice'; Destination='SystemProtection' }
    @{ Id='BitLocker'; Page='EssentialReview'; Aliases='bitlocker encryption disable'; Scope='TweakDevice'; Destination='Encryption' }
    @{ Id='ConsumerFeatures'; Page='EssentialReview'; Aliases='windows consumer experiences suggestions'; Scope='TweakDevice' }
    @{ Id='DeliveryOptimization'; Page='EssentialReview'; Aliases='download mode p2p peer updates'; Scope='TweakDevice'; Destination='DeliveryOptimization' }
    @{ Id='FolderDiscovery'; Page='FolderOptions'; Aliases='file explorer automatic folder discovery foldertype'; Scope='TweakAccount' }
    @{ Id='Hibernation'; Page='EssentialReview'; Aliases='hibernate hiberfil fast startup sleep'; Scope='TweakDevice'; Destination='Power' }
    @{ Id='StoreSearch'; Page='EssentialReview'; Aliases='microsoft store recommended search results'; Scope='TweakAccount'; Destination='StoreHome' }
    @{ Id='CompanionApps'; Page='EssentialReview'; Aliases='prevent device companion apps metadata'; Scope='TweakDevice' }
    @{ Id='ServiceStartup'; Page='EssentialReview'; Aliases='services set to manual sysmain wsearch spooler'; Scope='TweakDevice'; Destination='Services' }
    @{ Id='StartLayout'; Page='EssentialReview'; Aliases='start menu previous layout legacy'; Scope='TweakDevice'; Destination='Start' }
    @{ Id='Wpbt'; Page='EssentialReview'; Aliases='windows platform binary table wpbt firmware'; Scope='TweakDevice' }
)
$advancedReviews = @(
    @{ Id='AdobeHosts'; Page='AdvancedReview'; Aliases='adobe url block list hosts'; Scope='TweakDevice' }
    @{ Id='HardwareUtc'; Page='AdvancedReview'; Aliases='date time set time to utc dual boot'; Scope='TweakDevice'; Destination='ClockSettings' }
    @{ Id='ReservedStorage'; Page='AdvancedReview'; Aliases='disable reserved storage updates'; Scope='TweakDevice'; Destination='StorageOverview' }
    @{ Id='Ipv6Components'; Page='AdvancedReview'; Aliases='ipv6 disable disabledcomponents'; Scope='TweakDevice'; Destination='NetworkOverview' }
    @{ Id='PreferIpv4'; Page='AdvancedReview'; Aliases='ipv6 set ipv4 as preferred prefix policy'; Scope='TweakDevice' }
    @{ Id='LogitechAssistant'; Page='AdvancedReview'; Aliases='logitech logi download assistant auto install disable'; Scope='TweakDevice'; Destination='StartupApps' }
    @{ Id='RazerInstaller'; Page='AdvancedReview'; Aliases='razer software auto install disable synapse'; Scope='TweakDevice'; Destination='InstalledApps' }
    @{ Id='RdpWarnings'; Page='AdvancedReview'; Aliases='rdp unsigned file warnings remote desktop'; Scope='TweakAdvancedBothScopes' }
    @{ Id='ServiceHostSplit'; Page='AdvancedReview'; Aliases='svchost.exe splitting disable threshold'; Scope='TweakDevice' }
    @{ Id='NotificationCenter'; Page='AdvancedReview'; Aliases='system tray notifications calendar disable toast'; Scope='TweakAccount'; Destination='NotificationSettings' }
    @{ Id='Teredo'; Page='AdvancedReview'; Aliases='teredo disable ipv6 tunnel xbox'; Scope='TweakDevice' }
)
# New entries with no earlier review page. Existing entries gain a real change through $registryRestart below.
$essential += @(
    @{ Id='TelemetryService'; Scope='TweakDevice'; Aliases='diagtrack connected user experiences telemetry service' }
    @{ Id='FastStartup'; Scope='TweakDevice'; Aliases='fast startup hiberboot shutdown بدء التشغيل السريع' }
    @{ Id='AutoEncryption'; Scope='TweakDevice'; Aliases='bitlocker automatic device encryption تشفير تلقائي' }
    @{ Id='AutoReboot'; Scope='TweakDevice'; Aliases='windows update automatic restart reboot إعادة تشغيل التحديثات' }
)
$privacy += @(
    @{ Id='WindowsSuggestions'; Aliases='ads tips suggestions lock screen start scoobe content delivery إعلانات اقتراحات' }
    @{ Id='InputPrivacy'; Aliases='typing inking speech feedback personalization الكتابة الصوت' }
)
$personalization += @(
    @{ Id='MenuDelay'; Aliases='menu show delay speed سرعة القوائم' }
    @{ Id='StartupDelay'; Aliases='startup apps delay serialize تأخير برامج البداية' }
)
$preferences += @(
    @{ Id='EdgeDebloat'; Scope='TweakDevice'; Aliases='microsoft edge debloat rewards shopping recommendations' }
    @{ Id='BraveDebloat'; Scope='TweakDevice'; Aliases='brave debloat wallet rewards vpn leo news' }
)
$advanced += @(
    @{ Id='GameBarController'; Aliases='xbox button controller game bar guide زر اليد' }
    @{ Id='KeyboardPopups'; Aliases='sticky keys filter keys toggle keys shift popup shortcut' }
    @{ Id='WindowedFlip'; Aliases='optimizations for windowed games borderless flip vrr' }
    @{ Id='HagsOn'; Scope='TweakDevice'; Aliases='hags hardware accelerated gpu scheduling' }
    @{ Id='PowerThrottling'; Scope='TweakDevice'; Aliases='power throttling ecoqos background' }
    @{ Id='TimerResolution'; Scope='TweakDevice'; Aliases='timer resolution global requests 0.5ms' }
)
# Services change how they start, so they follow the new choice after a restart. Scheduled tasks follow it at once.
$serviceEntries = @(
    @{ Id='SvcPrinter'; Scope='TweakDevice'; Aliases='print spooler printer الطابعة طباعة' }
    @{ Id='SvcScanner'; Scope='TweakDevice'; Aliases='scanner wia stisvc سكانر' }
    @{ Id='SvcFax'; Scope='TweakDevice'; Aliases='fax فاكس' }
    @{ Id='SvcXboxLive'; Scope='TweakDevice'; Aliases='xbox live auth game save network xblauthmanager اكس بوكس' }
    @{ Id='SvcXboxPad'; Scope='TweakDevice'; Aliases='xbox controller accessory gip يد اكس بوكس' }
    @{ Id='SvcBluetooth'; Scope='TweakDevice'; Aliases='bluetooth bthserv بلوتوث' }
    @{ Id='SvcHotspot'; Scope='TweakDevice'; Aliases='mobile hotspot icssvc هوت سبوت' }
    @{ Id='SvcPhone'; Scope='TweakDevice'; Aliases='phone service telephony جوال' }
    @{ Id='SvcNfc'; Scope='TweakDevice'; Aliases='nfc payments semgrsvc دفع' }
    @{ Id='SvcSearch'; Scope='TweakDevice'; Aliases='windows search wsearch indexing فهرسة بحث' }
    @{ Id='SvcSysMain'; Scope='TweakDevice'; Aliases='sysmain superfetch prefetch سوبرفتش' }
    @{ Id='SvcCompat'; Scope='TweakDevice'; Aliases='program compatibility assistant pcasvc توافق' }
    @{ Id='SvcLinks'; Scope='TweakDevice'; Aliases='distributed link tracking trkwks اختصارات' }
    @{ Id='SvcRemote'; Scope='TweakDevice'; Aliases='remote desktop rdp termservice registry تحكم عن بعد' }
    @{ Id='SvcMediaShare'; Scope='TweakDevice'; Aliases='media player network sharing wmpnetworksvc مشاركة' }
    @{ Id='SvcDiscovery'; Scope='TweakDevice'; Aliases='network discovery ssdp upnp fdphost شبكة' }
    @{ Id='SvcOfflineFiles'; Scope='TweakDevice'; Aliases='offline files csc ملفات' }
    @{ Id='SvcLocation'; Scope='TweakDevice'; Aliases='location geolocation lfsvc موقع' }
    @{ Id='SvcMaps'; Scope='TweakDevice'; Aliases='maps mapsbroker خرائط' }
    @{ Id='SvcSensors'; Scope='TweakDevice'; Aliases='sensor service rotation حساسات' }
    @{ Id='SvcBiometric'; Scope='TweakDevice'; Aliases='biometric windows hello fingerprint بصمة' }
    @{ Id='SvcSmartCard'; Scope='TweakDevice'; Aliases='smart card scardsvr بطاقة' }
    @{ Id='SvcErrorReport'; Scope='TweakDevice'; Aliases='windows error reporting wersvc أعطال' }
    @{ Id='SvcInsider'; Scope='TweakDevice'; Aliases='windows insider wisvc تجريبي' }
    @{ Id='SvcRetail'; Scope='TweakDevice'; Aliases='retail demo عرض' }
    @{ Id='SvcFamily'; Scope='TweakDevice'; Aliases='parental controls family wpcmonsvc عائلة' }
    @{ Id='SvcWallet'; Scope='TweakDevice'; Aliases='wallet محفظة' }
    @{ Id='TaskCeip'; Scope='TweakDevice'; Aliases='consolidator usbceip ceip استخدام' }
    @{ Id='TaskAppraiser'; Scope='TweakDevice'; Aliases='compatibility appraiser compattelrunner توافق' }
    @{ Id='TaskDisk'; Scope='TweakDevice'; Aliases='disk diagnostic autochk proxy قرص' }
    @{ Id='TaskFeedback'; Scope='TweakDevice'; Aliases='feedback siuf dmclient تقييم' }
    @{ Id='TaskErrors'; Scope='TweakDevice'; Aliases='queuereporting error أعطال' }
    @{ Id='TaskMaps'; Scope='TweakDevice'; Aliases='maps update خرائط' }
    @{ Id='TaskXbox'; Scope='TweakDevice'; Aliases='xblgamesave xbox اكس بوكس' }
    @{ Id='TaskFamily'; Scope='TweakDevice'; Aliases='family safety عائلة' }
    @{ Id='TaskMedia'; Scope='TweakDevice'; Aliases='media sharing وسائط' }
    @{ Id='TaskOffice'; Scope='TweakDevice'; Aliases='office telemetry performance monitor اوفيس' }
)
# Entries handled by RegistryTweaks.ps1 and when each change becomes visible.
$registryRestart = @{
    TweakRestartNone='AdvertisingId','WindowsSuggestions','InputPrivacy','GameBarController','NewOutlook','FastStartup','AutoEncryption','AutoReboot',
        'StartupDelay','LogonBlur','LogonVerbose','CompanionApps','ActivityHistory','ConsumerFeatures','DeliveryOptimization','LocationAccess',
        'OptionalDiagnostics','LockScreen','StartupNumLock','SettingsHome'
    TweakRestartExplorer='ClassicContextMenu','StartBing','WidgetsButton'
    TweakRestartSignOut='PerformanceEffects','MenuDelay','KeyboardPopups'
    TweakRestartGame='WindowedFlip'
    TweakRestartBrowser='EdgeStartupBoost','EdgeBackgroundApps','EdgeFeed','EdgeDebloat','BraveBackgroundApps','BraveDebloat'
    TweakRestartWindows='TelemetryService','LongPaths','BsodVerbose','Wpbt','RecallSnapshots','BackgroundApps','HardwareUtc','Hvci','HagsOn','PowerThrottling','TimerResolution'
}
$registryRestart.TweakRestartWindows += @($serviceEntries.Id | Where-Object { $_ -like 'Svc*' })
$registryRestart.TweakRestartNone += @($serviceEntries.Id | Where-Object { $_ -like 'Task*' })
# These run as the signed-in account. Every other registry entry needs administrator approval.
$accountRegistry = 'AdvertisingId','NewOutlook','ClassicContextMenu','WindowsSuggestions','InputPrivacy','PerformanceEffects','MenuDelay','StartupDelay','GameBarController','KeyboardPopups','WindowedFlip'
function Set-RegistryEntry($Setting) {
    foreach ($restart in $registryRestart.Keys) {
        if ($Setting.Id -notin $registryRestart[$restart]) { continue }
        $Setting.Tier = 'Direct'
        $Setting.Engine = 'Registry'
        $Setting.Restart = $restart
        $Setting.Warning = 'TweakHover' + $Setting.Id
        $Setting.Admin = $Setting.Id -notin $accountRegistry
        $Setting.Scope = if ($Setting.Admin -and $Setting.Id -ne 'StartBing') { 'TweakDevice' } else { 'TweakAccount' }
        $Setting.Remove('Page')
    }
}
$nativeGroups = @(
    @{ Category='Advanced'; LabelPrefix='TweakAdvanced'; Entries=$advancedReviews }
    @{ Category='Essential'; LabelPrefix='TweakEssential'; Entries=$essential }
    @{ Category='Advanced'; LabelPrefix='TweakAdvanced'; Entries=$preferences }
    @{ Category='Removal'; LabelPrefix='TweakRemoval'; Entries=$removals }
    @{ Category='Personalization'; LabelPrefix='TweakPersonal'; Entries=$personalization }
    @{ Category='Advanced'; LabelPrefix='TweakAdvanced'; Entries=$advanced }
    @{ Category='Privacy'; LabelPrefix='TweakPrivacy'; Entries=$privacy }
    @{ Category='Maintenance'; LabelPrefix='TweakMaintenance'; Entries=$maintenance }
    @{ Category='Services'; LabelPrefix='TweakService'; Entries=$serviceEntries }
)
foreach ($group in $nativeGroups) {
    foreach ($setting in $group.Entries) {
        $setting.Category = $group.Category
        $setting.Tier = 'Native'
        $setting.Label = $group.LabelPrefix + $setting.Id
        $setting.Warning = $setting.Label + 'Guide'
        if ($setting.Id -in 'WindowsColors','EndTask','AlwaysShowScrollbars','ExplorerStartup','TaskbarSearch','StartRecommendations','AppLaunchTracking',
            'PersonalizedOffers','SettingsSuggestedContent','WindowSnapping','StickyKeys','ExplorerHome','ExplorerGallery',
            'StorageSense','FolderDiscovery','BatteryPercentage','ExplorerExtensions','ExplorerHiddenItems','TaskbarAlignment','TaskView') {
            $setting.Tier = 'Direct'
            $setting.Restart = if ($setting.Id -in 'WindowSnapping','StickyKeys') { 'TweakShellSignIn' } else { 'TweakShellReload' }
            $setting.Engine = 'ShellPreference'
        }
        if (!$setting.Scope) { $setting.Scope = 'TweakAccount' }
        Set-RegistryEntry $setting
    }
}
$catalog = @((Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'lib\Barq.Tweaks.psd1')).Entries) + $personalization + $privacy + $maintenance + $serviceEntries + $advanced + $preferences + $removals + $essential + $advancedReviews + @(
    @{Id='AdapterDns'; Category='Network'; Label='TweakAdapterDns'; Tier='Dns'; Scope='TweakDevice'; Warning='TweakHoverAdapterDns'; Aliases='dns network adapter ethernet wifi ipv4 ipv6'}
)
# The classic window keeps Memory Integrity as information. The desktop app can change it behind an anti-cheat check.
$integrity = $catalog | Where-Object { $_.Id -eq 'Hvci' }
$integrity.Category = 'Experimental'
$integrity.Label = 'TweakHvciOff'
Set-RegistryEntry $integrity
$registryScript = Join-Path $PSScriptRoot 'RegistryTweaks.ps1'

if ($Action -eq 'Group') {
    if (!$Mode -or !$Items) { throw 'Provide a mode and account tweaks.' }
    ConvertTo-Json -InputObject (& $registryScript -Scope Account -Action $Mode -Items $Items) -Compress
    return
}
if ($Action -eq 'States') {
    $selected = if ($Items) { $Items.Split(',') } else { @($catalog | Where-Object { $_.Tier -in 'Direct','Setting' } | ForEach-Object Id) }
    $registry = @{}
    foreach ($scope in 'Account','Machine') {
        $wanted = @($catalog | Where-Object { $_.Engine -eq 'Registry' -and $_.Id -in $selected -and [bool]$_.Admin -eq ($scope -eq 'Machine') } | ForEach-Object Id)
        if (!$wanted.Count) { continue }
        $read = & $registryScript -Scope $scope -Items ($wanted -join ',')
        foreach ($key in $read.Keys) { $registry[$key] = ConvertTo-Json -InputObject $read[$key] -Depth 4 -Compress }
    }
    $parts = @(foreach ($name in $selected) {
        if (!($catalog | Where-Object { $_.Id -ceq $name })) { throw 'Unknown Barq tweak.' }
        $json = if ($registry.ContainsKey($name)) { $registry[$name] }
            else { try { & $PSCommandPath -Action Inspect -Id $name } catch { 'null' } }
        '"' + $name + '":' + $json
    })
    '{' + ($parts -join ',') + '}'
    return
}
if ($Action -eq 'RecoverySelection') {
    # Discovery only. Each engine still validates the record and current state on review.
    $root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq'
    $saved = @(foreach ($scope in 'Account','Machine') {
        $read = & $registryScript -Scope $scope
        $read.Keys | Where-Object { $read[$_].hasRecovery }
    })
    $ids = @(foreach ($row in $catalog) {
        if ($row.Engine -eq 'Registry') { if ($row.Id -in $saved) { $row.Id }; continue }
        $files = @('Original.bin')
        if ($row.Engine -eq 'ShellPreference') { $folder = "ShellRecovery\$($row.Id)" }
        elseif ($row.Tier -eq 'Setting') { $folder = "GamingRecovery\$($row.Id)" }
        elseif ($row.Tier -eq 'Direct') {
            $folder = "$($row.Id)Recovery"
            if ($row.Id -eq 'PowerPlans') { $folder='PowerPlanRecovery'; $files += 'SelectedPlanOriginal.bin' }
            if ($row.Id -eq 'GameMode') { $files += 'AbsentOriginal.bin' }
        } else { continue }
        foreach ($file in $files) {
            if ([IO.File]::Exists((Join-Path $root "$folder\$file"))) { $row.Id; break }
        }
    })
    ConvertTo-Json -InputObject $ids -Compress
    return
}
if ($Action -eq 'Catalog') {
    foreach ($row in $catalog) {
        switch ($row.Id) {
            PowerPlans { $row.Aliases='ultimate performance profile enable disable power plans balanced خطة الطاقة' }
            PointerPrecision { $row.Aliases='mouse acceleration enhance pointer precision تسارع الماوس' }
            Mpo { $row.Aliases='multiplane overlay multi plane compatibility' }
        }
    }
    ConvertTo-Json -InputObject @($catalog) -Depth 4 -Compress
    return
}
$entry = $catalog | Where-Object { $_.Id -ceq $Id }
if (!$entry) { throw 'Unknown Barq tweak.' }
if ($entry.Engine -eq 'ShellPreference') {
    if ($Action -ne 'Inspect' -and !$Expected) { '{"status":"TweakExternalChange"}'; return }
    $result = & (Join-Path $PSScriptRoot 'DesktopShellPreference.ps1') -Action $Action -Id $Id -Choice $Choice -Expected $Expected -Confirm:$false
    ConvertTo-Json -InputObject $result -Depth 4 -Compress
    return
}

if ($entry.Engine -eq 'Registry') {
    # Changes go through the grouped host actions, which separate account and administrator work.
    if ($Action -ne 'Inspect') { '{"status":"TweakUnavailable"}'; return }
    $read = & $registryScript -Scope $(if ($entry.Admin) {'Machine'} else {'Account'}) -Items $Id
    ConvertTo-Json -InputObject $read[$Id] -Depth 4 -Compress
    return
}
if ($entry.Id -eq 'AdapterDns') { '{"status":"TweakUnavailable","options":[]}'; return }
if ($entry.Tier -eq 'Native') {
    if ($Action -ne 'Inspect') { '{"status":"TweakUnavailable"}'; return }
    if ($entry.Page -eq 'PackageReview') {
        $result = @{options=@();readings=@();packages=@()}
        try {
            if ($Id -eq 'WidgetsPackage') {
                $package = Get-AppxPackage -Name MicrosoftWindows.Client.WebExperience -ErrorAction Stop |
                    Where-Object PackageFamilyName -eq 'MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy'
                $result.readings = @(@{label='TweakAccount';value=$(if ($package) {'TweakReviewInstalled'} else {'TweakReviewAbsent'})})
            } else {
                $result.packages = @(Get-AppxPackage -PackageTypeFilter Main -ErrorAction Stop |
                    Where-Object { $_.NonRemovable -eq $false -and !$_.IsFramework -and !$_.IsResourcePackage -and
                        $_.SignatureKind -ne 'System' -and $_.Name -cmatch '\A[A-Za-z0-9.-]{3,50}\z' } |
                    Select-Object -ExpandProperty Name | Sort-Object -Unique)
                $result.removable = @(& (Join-Path $PSScriptRoot 'DesktopAppRemoval.ps1') | Where-Object { $_ -in $result.packages })
                $result.readings = @(@{label='TweakPackageCount';value="Value:$($result.packages.Count)"})
            }
        } catch {
            $result.readings = @(@{label='TweakAccount';value='TweakReviewUnknown'})
        }
        ConvertTo-Json -InputObject $result -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'AdvancedReview') {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        . (Join-Path $PSScriptRoot 'DesktopAdvanced.ps1')
        ConvertTo-Json -InputObject @{ readings=@(Get-AdvancedReadings $Id); options=@() } -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'EssentialReview') {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        . (Join-Path $PSScriptRoot 'DesktopEssential.ps1')
        ConvertTo-Json -InputObject @{ readings=@(Get-EssentialReadings $Id); options=@() } -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'CloudReview') {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        . (Join-Path $PSScriptRoot 'DesktopCloudReview.ps1')
        ConvertTo-Json -InputObject @{ readings=@(Get-CloudReadings $Id); options=@() } -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'PrivacyReview') {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        ConvertTo-Json -InputObject @{ readings=@(Get-PrivacyReadings $Id); options=@() } -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'PreferenceReview') {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        ConvertTo-Json -InputObject @{ readings=@(Get-PreferenceReadings $Id); options=@() } -Depth 4 -Compress
        return
    }
    if ($entry.Page -eq 'AppReview') {
        & (Join-Path $PSScriptRoot 'DesktopAppReview.ps1') -Id $Id
        return
    }
    $readings = @(switch ($entry.Read) {
        'TaskbarDa' {
            . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
            $saved = Read-PreferenceValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' $entry.Read
            @{ label='TweakPersonalSavedValue'; value="TweakReview$saved" }
            $allowed = Read-PreferenceValue 'HKLM\SOFTWARE\Policies\Microsoft\Dsh' AllowNewsAndInterests
            $blocked = Read-PreferenceValue 'HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\NewsAndInterests' DisableWidgetsBoard
            @{ label='TweakWidgetsAllow'; value="TweakReview$allowed" }
            @{ label='TweakWidgetsBlock'; value="TweakReview$blocked" }
        }
    })
    ConvertTo-Json -InputObject @{ readings=$readings; options=@() } -Depth 4 -Compress
    return
}

function New-Choice($Value,$Label) { @{ value=[string]$Value; label=$Label } }

function Get-Preview {
    $options = @()
    $current = 'TweakUnknownState'
    $recovery = $null
    $recoveryFolder = $null
    $canRestore = $false
    $reason = $null
    $context = $null
    if ($entry.Tier -eq 'Setting') {
        $engine = Join-Path $PSScriptRoot 'GamingSetting.ps1'
        $state = & $engine -Id $Id
        $labels = switch ($Id) {
            'PointerPrecision' { 'Off','On' }
            'SysMain' { 'SysMainStateStopped','SysMainStateRunning' }
            'Mpo' { 'MpoOverrideStored','MpoWindowsDefault' }
            default { 'TweakPcieLevel0','TweakPcieLevel1','TweakPcieLevel2' }
        }
        $displayTimeout = $Id -in 'DisplayTimeoutAc','DisplayTimeoutDc'
        if ($state.state) {
            $value = $state.state.display
            $current = if ($displayTimeout) { "Seconds:$value" } else { $labels[$value] }
            if ($state.canApply) {
                $available = if ($displayTimeout) { $state.choices } elseif ($Id -in 'SysMain','Mpo') { 0 } else { 0..($labels.Count-1) }
                $options = @(foreach ($option in $available) {
                    if ($option -ne $value) { New-Choice $option $(if ($displayTimeout) {"Seconds:$option"} else {$labels[$option]}) }
                })
            }
            $context = if ($state.serviceSummary) { $state.serviceSummary } else { $state.state.target }
        }
        $canRestore = $state.canRestore
        $reason = $state.reason
        if (!$state.hasRecovery) {
            # A disabled service and a stored override are the result this tweak aims for, whoever set them.
            if ($Id -eq 'SysMain' -and $state.serviceSummary -match '^Stopped / (Disabled|Manual)$') {
                $current = 'SysMainStateStopped'; $options = @(); $reason = 'TweakAlreadyApplied'
            }
            if ($Id -eq 'Mpo' -and $current -ceq 'MpoOverrideStored') { $reason = 'TweakAlreadyApplied' }
            if ($Id -like '*Dc' -and !$state.state -and !@(Get-CimInstance Win32_Battery -Property DeviceID -ErrorAction SilentlyContinue).Count) { $reason = 'TweakBatteryMissing' }
        }
        $recovery = "%LOCALAPPDATA%\Barq\GamingRecovery\$Id\GamingSetting.ps1 -Id $Id -Action Restore"
        $recoveryFolder = "GamingRecovery\$Id"
    } elseif ($entry.Tier -eq 'Direct') {
        $name = if ($Id -eq 'PowerPlans') { 'PowerPlan' } else { $Id }
        $engine = Join-Path $PSScriptRoot "$name.ps1"
        $state = & $engine -Action Inspect
        switch ($Id) {
            'GameMode' {
                $current = 'GameMode' + $state.state
                if ($state.canApply) { $options = @(New-Choice 'On' 'On') }
            }
            'PowerPlans' {
                if ($state.active) {
                    $activeName = ($state.plans | Where-Object id -EQ $state.active | Select-Object -First 1).name
                    $current = 'Value:' + $(if ($activeName) {$activeName} else {$state.active})
                }
                $options = @(foreach ($option in $state.choices) { New-Choice $option ('Plan:' + $option) })
            }
            'FortniteGraphics' {
                $current = 'Graphics' + $state.preference
                $context = $state.executable
                if ($state.canApply) { $options = @(New-Choice 'HighPerformance' 'GraphicsHighPerformance') }
                elseif ($state.preference -ceq 'NotFound') { $reason = 'TweakNotInstalled' }
                elseif (!$state.hasRecovery -and @($state.adapters).Count -eq 1) { $reason = 'TweakOneGpu' }
            }
            'BackgroundRecording' {
                $current = $state.preference
                if ($state.canDisable) { $options = @(New-Choice 'Off' 'Off') }
                # Game recording is off for the whole PC or the account, so background recording cannot run.
                elseif (!$state.hasRecovery -and ($state.policy -ceq 'Off' -or $state.gameRecording -ceq 'Off')) { $current = 'Off'; $reason = 'TweakAlreadyApplied' }
            }
            'XboxStartup' {
                $current = $state.state
                if ($state.canDisable) { $options = @(New-Choice 'Off' 'Off') }
            }
        }
        $restoreProperty = $state.PSObject.Properties['canRestore']
        $canRestore = if ($restoreProperty) { $restoreProperty.Value } else { $state.hasRecovery }
        $recovery = "%LOCALAPPDATA%\Barq\${name}Recovery\$name.ps1 -Action Restore"
        $recoveryFolder = "${name}Recovery"
    }
    $saved = $null -ne $state -and $state.hasRecovery
    $token = $null
    if ($state) {
        $records = @()
        if ($saved -and $recoveryFolder) {
            $folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\$recoveryFolder"
            $records = @(foreach ($name in 'Original.bin','AbsentOriginal.bin','SelectedPlanOriginal.bin') {
                $path = Join-Path $folder $name
                if ([IO.File]::Exists($path)) { "$name=$((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash)" }
            })
        }
        $hash = [Security.Cryptography.SHA256]::Create()
        try {
            $serialized = ConvertTo-Json -InputObject @($Id,$state,$records) -Depth 10 -Compress
            $token = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($serialized))).Replace('-','')
        } finally { $hash.Dispose() }
    }
    @{ state=$state; engine=$engine; current=$current; options=$options; recovery=$recovery; token=$token;
        canRestore=[bool]$canRestore; hasRecovery=[bool]$saved; reason=$(if ($reason) {[string]$reason} else {$null}); context=$(if ($context) {[string]$context} else {$null}) }
}

$preview = Get-Preview
if ($Action -eq 'Inspect') {
    $preview.Remove('state')
    $preview.Remove('engine')
    ConvertTo-Json -InputObject $preview -Depth 6 -Compress
    return
}
if (!$Expected -or $Expected -cne $preview.token) { '{"status":"TweakExternalChange"}'; return }
$state = $preview.state
$arguments = @{ Confirm=$false; Action=$Action }
if ($entry.Tier -eq 'Setting') { $arguments.Id = $Id }
if ($Action -eq 'Restore') {
    if (!$preview.canRestore -or $Choice) { '{"status":"TweakUnavailable"}'; return }
} else {
    if (!$Choice -or $Choice -cnotin $preview.options.value) { '{"status":"TweakUnavailable"}'; return }
    if ($entry.Tier -eq 'Setting') { $arguments.Expected=$state.token; $arguments.Desired=[uint32]$Choice }
    else {
        switch ($Id) {
            'GameMode' { $arguments.Expected=$state.state; $arguments.Desired=$Choice }
            'PowerPlans' { $arguments.Expected=$state.active; $arguments.Desired=$Choice }
            'FortniteGraphics' { $arguments.ExpectedPath=$state.executable; $arguments.ExpectedToken=$state.stateToken }
            'BackgroundRecording' { $arguments.Action='Disable'; $arguments.ExpectedPolicy=$state.policy; $arguments.ExpectedGameRecording=$state.gameRecording }
            'XboxStartup' { $arguments.Action='Disable'; $arguments.ExpectedVersion=$state.version }
        }
    }
}
$result = & $preview.engine @arguments
ConvertTo-Json -InputObject @{status=$result.status} -Compress

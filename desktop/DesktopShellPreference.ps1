#requires -Version 5.1
# Standalone current-user recovery. No dependency on the portable package.
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('WindowsColors','EndTask','AlwaysShowScrollbars','ExplorerStartup','TaskbarSearch','StartRecommendations','AppLaunchTracking',
        'PersonalizedOffers','SettingsSuggestedContent','WindowSnapping','StickyKeys','ExplorerHome','ExplorerGallery',
        'StorageSense','FolderDiscovery','BatteryPercentage','ExplorerExtensions','ExplorerHiddenItems','TaskbarAlignment','TaskView')][string]$Id,
    [ValidateSet('Inspect','Apply','Restore')][string]$Action='Inspect',
    [string]$Choice,
    [string]$Expected
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Add-Type -AssemblyName System.Security
$advanced = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$definition = switch ($Id) {
    WindowsColors { @{
        path='Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        name=@('SystemUsesLightTheme','AppsUseLightTheme')
        values=[ordered]@{ColorsDark=0;ColorsLight=1}
        modes=[ordered]@{
            ColorsDark='ColorsDark'; ColorsLight='ColorsLight'
            TweakDarkWindows='ColorsDark|ColorsLight'; TweakDarkApps='ColorsLight|ColorsDark'
        }
        partial=@{
            'ColorsDark|ExplorerDefault'='TweakDarkWindowsOnly'
            'ColorsLight|ExplorerDefault'='TweakLightWindowsOnly'
            'ExplorerDefault|ColorsDark'='TweakDarkAppsOnly'
            'ExplorerDefault|ColorsLight'='TweakLightAppsOnly'
        }
    } }
    ExplorerExtensions { @{ path=$advanced; name='HideFileExt'; legacy='Extensions'; values=[ordered]@{ExplorerShow=0;ExplorerHide=1} } }
    ExplorerHiddenItems { @{ path=$advanced; name='Hidden'; legacy='HiddenItems'; values=[ordered]@{ExplorerShow=1;ExplorerHide=2} } }
    TaskbarAlignment { @{ path=$advanced; name='TaskbarAl'; legacy='TaskbarAlignment'; values=[ordered]@{ExplorerLeft=0;ExplorerCenter=1} } }
    TaskView { @{ path=$advanced; name='ShowTaskViewButton'; legacy='TaskView'; values=[ordered]@{ExplorerShow=1;ExplorerHide=0} } }
    BatteryPercentage { @{ path=$advanced; name='IsBatteryPercentageEnabled'; values=[ordered]@{On=1;Off=0} } }
    StorageSense { @{ path='Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy'; name='01'; values=[ordered]@{Off=0;On=1} } }
    FolderDiscovery { @{ path='Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\Bags\AllFolders\Shell'; name='FolderType'; values=[ordered]@{TweakReviewGeneric='NotSpecified'} } }
    ExplorerHome { @{ path='Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}'; name='System.IsPinnedToNameSpaceTree'; values=[ordered]@{ExplorerHide=0;ExplorerShow=1} } }
    ExplorerGallery { @{ path='Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}'; name='System.IsPinnedToNameSpaceTree'; values=[ordered]@{ExplorerHide=0;ExplorerShow=1} } }
    WindowSnapping { @{ path='Control Panel\Desktop'; name='WindowArrangementActive'; values=[ordered]@{Off='0';On='1'} } }
    StickyKeys { @{ path='Control Panel\Accessibility\StickyKeys'; name='Flags' } }
    EndTask { @{ path="$advanced\TaskbarDeveloperSettings"; name='TaskbarEndTask'; values=[ordered]@{On=1;Off=0} } }
    AlwaysShowScrollbars { @{ path='Control Panel\Accessibility'; name='DynamicScrollbars'; values=[ordered]@{On=0;Off=1} } }
    ExplorerStartup { @{ path=$advanced; name='LaunchTo'; values=[ordered]@{TweakShellHome=2;TweakShellPC=1} } }
    # HKCU search style codes differ from the device policy enumeration.
    TaskbarSearch { @{ path='Software\Microsoft\Windows\CurrentVersion\Search'; name='SearchboxTaskbarMode'
        values=[ordered]@{TweakSearchIcon=1;TweakSearchLabel=3;TweakSearchBox=2;ExplorerHide=0} } }
    StartRecommendations { @{ path=$advanced; name='Start_IrisRecommendations'; values=[ordered]@{Off=0;On=1} } }
    AppLaunchTracking { @{ path=$advanced; name='Start_TrackProgs'; values=[ordered]@{Off=0;On=1} } }
    PersonalizedOffers { @{ path='Software\Microsoft\Windows\CurrentVersion\Privacy'; name='TailoredExperiencesWithDiagnosticDataEnabled'; values=[ordered]@{Off=0;On=1} } }
    SettingsSuggestedContent { @{ path='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        name=@('SubscribedContent-338393Enabled','SubscribedContent-353694Enabled','SubscribedContent-353696Enabled')
        values=[ordered]@{Off=0;On=1} } }
}
$folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\ShellRecovery\$Id"
$backup = Join-Path $folder 'Original.bin'
$helper = Join-Path $folder 'DesktopShellPreference.ps1'
$machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid

function Test-ShellRestriction($Hive,$Path,$Name,[switch]$AnyValue) {
    $key = $Hive.OpenSubKey($Path)
    try {
        if (!$key -or $Name -notin $key.GetValueNames()) { return $false }
        return ($AnyValue -or $key.GetValueKind($Name) -ne 'DWord' -or $key.GetValue($Name) -ne 0)
    } finally { if ($key) { $key.Dispose() } }
}

function Read-BatteryEnvironment {
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion')
    try {
        $build = $key.GetValue('CurrentBuild')
        $revision = $key.GetValue('UBR')
        $client = $key.GetValue('InstallationType')
    } finally { if ($key) { $key.Dispose() } }
    Add-Type -AssemblyName System.Windows.Forms
    @{build=$build; revision=$revision; client=$client
      status=[int][System.Windows.Forms.SystemInformation]::PowerStatus.BatteryChargeStatus}
}

function Get-BatteryRestriction {
    try {
        $environment = Read-BatteryEnvironment
        if ($environment.status -isnot [int] -or $environment.status -eq 255) { return 'TweakBatteryUnknown' }
        if ($environment.status -band 128) { return 'TweakBatteryMissing' }
        if ($environment.status -lt 0 -or $environment.status -gt 15) { return 'TweakBatteryUnknown' }
        # Stay within the project's two client builds. Feature availability can still vary.
        if ($environment.client -ne 'Client' -or $environment.build -notin '26100','26200' -or
            $environment.revision -isnot [int] -or $environment.revision -lt 7019) { return 'TweakBatteryBuild' }
    } catch { return 'TweakBatteryUnknown' }
}

function Get-ShellRestriction {
    $device = [Microsoft.Win32.Registry]::LocalMachine
    $account = [Microsoft.Win32.Registry]::CurrentUser
    $shell = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    $mdm = 'Software\Microsoft\PolicyManager\current\device'
    $cloud = 'Software\Policies\Microsoft\Windows\CloudContent'
    try {
        if ($Id -eq 'WindowsColors') {
            $legacy = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\WindowsColorsRecovery\Original.bin'
            if (Test-Path -LiteralPath $legacy -ErrorAction Stop) { return 'TweakShellLegacyRecovery' }
            foreach ($hive in $account,$device) {
                if ((Test-ShellRestriction $hive $shell NoThemesTab) -or
                    (Test-ShellRestriction $hive 'Software\Microsoft\Windows\CurrentVersion\Policies\System' NoDispAppearancePage)) {
                    return 'TweakShellManaged'
                }
            }
        }
        if ($definition.ContainsKey('legacy')) {
            $legacy = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\ExplorerOptionsRecovery\$($definition.legacy).bin"
            if (Test-Path -LiteralPath $legacy -ErrorAction Stop) { return 'TweakShellLegacyRecovery' }
        }
        if ($Id -eq 'StorageSense' -and
            ((Test-ShellRestriction $device 'Software\Policies\Microsoft\Windows\StorageSense' AllowStorageSenseGlobal -AnyValue) -or
             (Test-ShellRestriction $device "$mdm\Storage" AllowStorageSenseGlobal -AnyValue))) { return 'TweakShellManaged' }
        if ($Id -in 'ExplorerHome','ExplorerGallery','FolderDiscovery','ExplorerExtensions','ExplorerHiddenItems') {
            if ((Test-ShellRestriction $account $shell NoFolderOptions) -or
                (Test-ShellRestriction $device $shell NoFolderOptions)) { return 'TweakShellManaged' }
        }
        if ($Id -in 'ExplorerHome','ExplorerGallery') {
            if ($Action -eq 'Apply' -or ![IO.File]::Exists($backup)) {
                $registration = $device.OpenSubKey($definition.path)
                if (!$registration) { return 'TweakPaneUnavailable' }
                $registration.Dispose()
                if (Test-ShellRestriction $account $advanced NavPaneShowAllFolders) { return 'TweakPaneAllFolders' }
            }
        }
        if ($Id -eq 'TaskbarSearch') {
            if ((Test-ShellRestriction $device 'Software\Policies\Microsoft\Windows\Windows Search' SearchOnTaskbarMode -AnyValue) -or
                (Test-ShellRestriction $device "$mdm\Search" ConfigureSearchOnTaskbarMode -AnyValue)) { return 'TweakShellManaged' }
        }
        foreach ($hive in $account,$device) {
            if ($Id -eq 'BatteryPercentage' -and
                ((Test-ShellRestriction $hive $shell HideSCAPower) -or
                 (Test-ShellRestriction $hive $shell NoTrayItemsDisplay))) { return 'TweakShellManaged' }
            if ($Id -eq 'PersonalizedOffers' -and
                (Test-ShellRestriction $hive $cloud DisableTailoredExperiencesWithDiagnosticData)) { return 'TweakShellManaged' }
            if ($Id -eq 'SettingsSuggestedContent' -and
                ((Test-ShellRestriction $hive $cloud DisableWindowsSpotlightFeatures) -or
                 (Test-ShellRestriction $hive $cloud DisableWindowsSpotlightOnSettings))) { return 'TweakShellManaged' }
            if ($Id -in 'EndTask','TaskbarSearch','StartRecommendations','BatteryPercentage','TaskView','TaskbarAlignment' -and
                ((Test-ShellRestriction $hive $shell NoSetTaskbar) -or
                 (Test-ShellRestriction $hive $shell TaskbarLockAll))) { return 'TweakShellManaged' }
            if ($Id -eq 'TaskView' -and
                ((Test-ShellRestriction $hive 'Software\Policies\Microsoft\Windows\Explorer' HideTaskViewButton -AnyValue) -or
                 (Test-ShellRestriction $device "$mdm\Start" HideTaskViewButton -AnyValue))) { return 'TweakShellManaged' }
            if ($Id -eq 'StartRecommendations' -and
                ((Test-ShellRestriction $hive $shell NoChangeStartMenu) -or
                 (Test-ShellRestriction $hive 'Software\Policies\Microsoft\Windows\Explorer' HideRecommendedSection) -or
                 (Test-ShellRestriction $device "$mdm\Start" HideRecommendedSection))) { return 'TweakShellManaged' }
            if ($Id -eq 'AppLaunchTracking' -and (Test-ShellRestriction $hive $shell NoInstrumentation)) { return 'TweakShellManaged' }
        }
        # A disconnected battery must not prevent recovery of the saved account preference.
        if ($Id -eq 'BatteryPercentage' -and ($Action -eq 'Apply' -or ![IO.File]::Exists($backup))) {
            Get-BatteryRestriction
        }
    } catch { return 'TweakShellPolicyUnknown' }
}

function Test-StickyFlags($Value) {
    # Only canonical decimal strings with SKF_AVAILABLE and known preference bits.
    return ($Value -is [string] -and $Value -cmatch '\A[1-9][0-9]{0,2}\z' -and
        [int]$Value -le 511 -and ([int]$Value -band 2) -ne 0)
}

function Read-ShellPart($key,$name) {
    if (!$key -or $name -notin $key.GetValueNames()) { return 'ExplorerDefault' }
    if ($Id -eq 'FolderDiscovery') {
        if ($key.GetValueKind($name) -ne 'String') { return 'ExplorerUnknown' }
        if ($key.GetValue($name) -ceq 'NotSpecified') { return 'TweakReviewGeneric' }
        return 'TweakReviewOther'
    }
    if ($Id -in 'WindowSnapping','StickyKeys') {
        if ($key.GetValueKind($name) -ne 'String') { return 'ExplorerUnknown' }
        $stored = $key.GetValue($name)
        if ($Id -eq 'StickyKeys') {
            if (Test-StickyFlags $stored) { return $stored }
        } elseif ($stored -ceq '1') { return 'On' }
        elseif ($stored -ceq '0') { return 'Off' }
        return 'ExplorerUnknown'
    }
    if ($key.GetValueKind($name) -ne 'DWord') { return 'ExplorerUnknown' }
    $number = $key.GetValue($name)
    foreach ($pair in $definition.values.GetEnumerator()) {
        if ($pair.Value -eq $number) { return $pair.Key }
    }
    return 'ExplorerUnknown'
}

function Read-ShellValue {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($definition.path)
    try {
        $parts = @(foreach ($name in $definition.name) { Read-ShellPart $key $name })
        if ($parts -contains 'ExplorerUnknown') { return 'ExplorerUnknown' }
        if (@($parts | Select-Object -Unique).Count -eq 1) { return $parts[0] }
        return $parts -join '|'
    } finally { if ($key) { $key.Dispose() } }
}

function Test-MixedState($Value) {
    return ($Id -eq 'SettingsSuggestedContent' -and $Value -is [string] -and
        $Value -cmatch '\A(?:On|Off|ExplorerDefault)(?:\|(?:On|Off|ExplorerDefault)){2}\z')
}

function Get-ShellLabel($Value) {
    if ($Id -eq 'WindowsColors' -and $Value) {
        if ($Value -cin $definition.partial.Keys) { return $definition.partial[$Value] }
        foreach ($mode in $definition.modes.Keys) {
            if ($Value -ceq $definition.modes[$mode]) { return $mode }
        }
    }
    if ($Id -eq 'StickyKeys' -and (Test-StickyFlags $Value)) {
        if ([int]$Value -band 1) { return 'On' }
        return 'Off'
    }
    if (Test-MixedState $Value) { return 'TweakShellMixed' }
    return $Value
}

function Set-ShellPart($key,$name,$value) {
    if ($value -ceq 'ExplorerDefault') { $key.DeleteValue($name,$false) }
    elseif ($Id -in 'WindowSnapping','FolderDiscovery') { $key.SetValue($name,$definition.values[$value],'String') }
    elseif ($Id -eq 'StickyKeys') {
        if (!(Test-StickyFlags $value)) { throw 'Invalid Sticky Keys value.' }
        $key.SetValue($name,$value,'String')
    }
    else { $key.SetValue($name,[int]$definition.values[$value],'DWord') }
}

function Write-ShellValue($Before,$Target) {
    $names = @($definition.name)
    $old = @($Before.Split('|'))
    $new = @($Target.Split('|'))
    if ($old.Count -eq 1) { $old = $old * $names.Count }
    if ($new.Count -eq 1) { $new = $new * $names.Count }
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($definition.path)
    $written = @()
    try {
        for ($i=0; $i -lt $names.Count; $i++) {
            if ($old[$i] -ceq $new[$i]) { continue }
            if ((Get-ShellRestriction) -or (Read-ShellPart $key $names[$i]) -cne $old[$i]) { throw 'Preference changed.' }
            Set-ShellPart $key $names[$i] $new[$i]
            $written += $i
        }
        $key.Flush()
        if ((Read-ShellValue) -cne $Target) { throw 'Shell preference verification failed.' }
    } catch {
        foreach ($i in $written) {
            if (!(Get-ShellRestriction) -and (Read-ShellPart $key $names[$i]) -ceq $new[$i]) {
                Set-ShellPart $key $names[$i] $old[$i]
            }
        }
        throw
    } finally { $key.Dispose() }
}

function Read-Original {
    if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid recovery length.' }
    $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
    $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    if ($record.schema -ne 1 -or $record.id -cne $Id -or $record.machine -cne $machine) {
        throw 'Invalid shell preference record.'
    }
    if ($Id -eq 'StorageSense' -and ($record.applied -cne 'Off' -or $record.original -cnotin 'ExplorerDefault','On')) {
        throw 'Invalid Storage Sense recovery record.'
    }
    if ($Id -eq 'WindowsColors') {
        if ($record.applied -isnot [string] -or $record.original -isnot [string] -or
            $record.applied -cnotin $definition.modes.Values -or $record.original -ceq $record.applied -or
            ($record.original -cne 'ExplorerDefault' -and $record.original -cnotin $definition.modes.Values -and
             $record.original -cnotin $definition.partial.Keys)) { throw 'Invalid color recovery record.' }
    } elseif ($Id -eq 'StickyKeys') {
        if (!(Test-StickyFlags $record.original) -or !(Test-StickyFlags $record.applied) -or
            ([int]$record.original -bxor [int]$record.applied) -ne 1) { throw 'Invalid Sticky Keys recovery record.' }
    } elseif ($record.applied -cnotin $definition.values.Keys -or $record.original -ceq $record.applied -or
        ($record.original -cne 'ExplorerDefault' -and $record.original -cnotin $definition.values.Keys -and !(Test-MixedState $record.original))) {
        throw 'Invalid shell preference record.'
    }
    return $record
}

function Save-Original($Original,$Applied) {
    if ($PSCommandPath -ine $helper) { [IO.File]::Copy($PSCommandPath,$helper,$true) }
    if ((Get-FileHash -LiteralPath $helper).Hash -cne (Get-FileHash -LiteralPath $PSCommandPath).Hash) {
        throw 'Independent recovery copy verification failed.'
    }
    $json = @{schema=1;id=$Id;original=$Original;applied=$Applied;machine=$machine} | ConvertTo-Json -Compress
    $encrypted = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($json),$null,'CurrentUser')
    $temporary = "$backup.$([guid]::NewGuid()).tmp"
    $stream = [IO.File]::Open($temporary,'CreateNew','Write','None')
    try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    [IO.File]::Move($temporary,$backup)
    $check = Read-Original
    if ($check.original -cne $Original -or $check.applied -cne $Applied) { throw 'Recovery verification failed.' }
}

function Get-ShellPreview {
    $current = try { Read-ShellValue } catch { 'ExplorerUnavailable' }
    $saved = [IO.File]::Exists($backup)
    $digest = ''
    $restore = $false
    $original = $null
    $reason = $null
    $options = @()
    if ($saved) {
        try {
            $digest = (Get-FileHash -LiteralPath $backup).Hash
            $record = Read-Original
            $original = $record.original
            $restore = $current -cin $record.applied,$record.original
            if (!$restore) { $reason = 'TweakExternalChange' }
        } catch { $reason = 'TweakShellInvalid' }
    } elseif ($Id -eq 'WindowsColors') {
        if ($current -ceq 'ExplorerDefault' -or $current -cin $definition.modes.Values -or $current -cin $definition.partial.Keys) {
            $options = @(foreach ($mode in $definition.modes.Keys) {
                if ($definition.modes[$mode] -cne $current) { @{value=$mode;label=$mode} }
            })
        }
    } elseif ($Id -eq 'StorageSense') {
        if ($current -cin 'On','ExplorerDefault') { $options = @(@{value='Off';label='Off'}) }
        elseif ($current -ceq 'Off') { $reason = 'TweakStorageAlreadyOff' }
    } elseif ($Id -eq 'FolderDiscovery') {
        if ($current -ceq 'ExplorerDefault') { $options = @(@{value='TweakReviewGeneric';label='TweakReviewGeneric'}) }
        elseif ($current -ceq 'TweakReviewGeneric') { $reason = 'TweakTemplateAlreadySet' }
        elseif ($current -ceq 'TweakReviewOther') { $reason = 'TweakTemplateCustom' }
    } elseif ($Id -eq 'StickyKeys') {
        if (Test-StickyFlags $current) {
            $next = if ([int]$current -band 1) { 'Off' } else { 'On' }
            $options = @(@{value=$next;label=$next})
        } else { $reason = 'TweakStickyUnavailable' }
    } elseif ($current -ceq 'ExplorerDefault' -or $current -cin $definition.values.Keys -or (Test-MixedState $current)) {
        $options = @(foreach ($value in $definition.values.Keys) {
            if ($value -cne $current) { @{value=$value;label=$value} }
        })
    }
    $restriction = Get-ShellRestriction
    if ($restriction) {
        $reason = $restriction
        $restore = $false
        $options = @()
    }
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes("$machine|$Id|$current|$saved|$digest|$restriction")
        $token = [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','')
    } finally { $hash.Dispose() }
    @{current=$current;original=$original;token=$token;options=$options;canRestore=$restore;hasRecovery=$saved;reason=$reason
      recovery="powershell.exe -NoProfile -File ""$helper"" -Id $Id -Action Restore"}
}

$preview = Get-ShellPreview
if ($Action -eq 'Inspect') {
    $preview.current = Get-ShellLabel $preview.current
    $preview.original = Get-ShellLabel $preview.original
    # Each of these policies turns the feature off, whatever the saved preference says.
    if ($preview.reason -ceq 'TweakShellManaged' -and $Id -in 'AppLaunchTracking','PersonalizedOffers','SettingsSuggestedContent') {
        $preview.current = 'Off'
        $preview.reason = 'TweakPolicyOff'
    }
    return $preview
}
if (!$Expected -and $Action -eq 'Restore' -and $PSCommandPath -ieq $helper) { $Expected = $preview.token }
if ($Expected -cne $preview.token) { return @{status='TweakExternalChange'} }
$proposed = if ($Action -eq 'Restore') { $preview.original } else { $Choice }
if (!$PSCmdlet.ShouldProcess("$Id ($(Get-ShellLabel $preview.current) -> $(Get-ShellLabel $proposed))",$Action)) { return }
$null = [IO.Directory]::CreateDirectory($folder)
$lock = [IO.File]::Open((Join-Path $folder 'Operation.lock'),'OpenOrCreate','ReadWrite','None')
try {
    $preview = Get-ShellPreview
    if ($Expected -cne $preview.token) { return @{status='TweakExternalChange'} }
    if ($Action -eq 'Apply') {
        if (!$preview.options.Count -or $Choice -cnotin $preview.options.value) { return @{status='TweakUnavailable'} }
        # Toggle SKF_STICKYKEYSON only. Keep sounds, hotkey and other flags intact.
        $target = if ($Id -eq 'StickyKeys') { [string]([int]$preview.current -bxor 1) }
                  elseif ($Id -eq 'WindowsColors') { $definition.modes[$Choice] }
                  else { $Choice }
        Save-Original $preview.current $target
    } else {
        if (!$preview.canRestore -or $Choice) { return @{status='TweakUnavailable'} }
        $target = (Read-Original).original
    }
    if ((Get-ShellRestriction) -or (Read-ShellValue) -cne $preview.current) { return @{status='TweakExternalChange'} }
    if ($preview.current -cne $target) { Write-ShellValue $preview.current $target }
    if ((Read-ShellValue) -cne $target) { throw 'Shell preference verification failed.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $folder "Restored-$([guid]::NewGuid()).bin"))
        return @{status='ExplorerRestored'}
    }
    return @{status='ExplorerApplied'}
} finally { $lock.Dispose() }

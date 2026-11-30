#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$DataRoot, [string]$SmokeDirectory, [string]$SmokeVisit, [switch]$SmokeCleanup, [switch]$SmokeStartupReview,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$CleanupLabCase
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Report.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.HagsTracking.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Links.psm1')
if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$reader = [Xml.XmlReader]::Create((Join-Path $PSScriptRoot 'ui\Measure.xaml'))
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
$window.SetResourceReference([Windows.FrameworkElement]::TagProperty,[Windows.SystemParameters]::ClientAreaAnimationKey)
$ui = @{}
foreach ($name in 'Layout','Language','TitleText','Lead','Status','Inputs','ConditionsTitle','Hint','Before','After','Compare','Inspect',
    'ConditionFields','Numbers','Confirmations','Evidence','Clear','EvidenceName','ResultsTitle','Open','Folder','ReportPath','Findings',
    'CleanupPreview','WindowsStorage','ShaderCache','WindowsIntegrity','StartupReview','StartupLab','CleanupLab','CleanupReviewSelection','StartupReviewSelection',
    'GameMode','GameModeSettings','GameModeApply','GameModeRestore','BackgroundRecording','OpenCaptures','DisableRecording','RestoreRecording','FortniteGraphics','OpenGraphics',
    'PowerPlans','OpenPowerOptions','ApplyBalanced','RestorePowerPlan','Hags','OpenHagsSettings','SaveHagsBaseline','PrepareHagsTest','RefreshHags',
    'WindowsColors','OpenWindowsColors','ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark','ColorsRestore',
    'ExplorerOptions','OpenExplorer','ExplorerToggleExtensions','ExplorerToggleHiddenItems','ExplorerRestoreExtensions','ExplorerRestoreHiddenItems',
    'TaskbarOptions','OpenTaskbar','ExplorerToggleTaskbarAlignment','ExplorerToggleTaskView','ExplorerRestoreTaskbarAlignment','ExplorerRestoreTaskView',
    'WingetCatalog','WingetPackage','WingetCheck','WingetInstall','WingetUninstall','PortableTools','PortableTool','PortablePage','PortableRun','PortableGuide',
    'WingetFilters','WingetSearch','WingetSearchLabel','WingetCategory','WingetQueueToggle','WingetQueueClear','WingetBatchInstall',
    'WingetQueueOpen','WingetQueueSave',
    'ObsProfiles','ObsScenes','ObsChoose','ObsPrepare','ObsOpenFolder',
    'Navigation','NavigationShell','NavigationSearch','NavigationPlaceholder','NavigationEmpty',
    'WorkspaceScroll','WorkspaceContent','WorkspaceHeading','PageIcon','WorkspacePanels','InputsScroll','DetailsPanel','DetailsScroll',
    'IdleStatusMark','BusyStatusMark','BusyStatusArc','SuccessStatusMark','ErrorStatusMark',
    'AppsTab','TweaksTab','MaintenanceTab','TestsTab','UpdatesTab','LinksTab',
    'AppsPanel','TweaksPanel','MaintenancePanel','TestsPanel','UpdatesPanel','LinksPanel',
    'InstalledApps','StorageSense','RoutineCleanup','PeriodicCleanup','SystemRepair','RepairWindows','OpenWindowsUpdate',
    'CleanupAgeLabel','CleanupAge','ScanWindowsImage',
    'GamingPreset','ClearTweaks','TweaksGamingGroup','TweaksXboxGroup','TweaksWindowsGroup',
    'InspectUpdate','OpenUpdateHistory','OpenUpdateAdvanced',
    'LinkNameLabel','LinkAddressLabel','LinkName','LinkAddress','LinkList','LinkSave','LinkNew','LinkOpen','LinkRemove',
    'FullTweak','XboxStartup','OpenXboxStartup','DisableXboxStartup','RestoreXboxStartup','CopyFortnitePath','ApplyGraphics','RestoreGraphics','RefreshTweak','ReviewTweaks','NextTweak',
    'AppsToolbar','WingetMatchCount','WingetEmpty','CompactDetails','PortableCatalogHint','AppSelection','AppIcon','AppName','AppIdentity','AppQueue','QueueHeading','QueueCount','QueueItems','QueueEmpty',
    'TweaksPlanHeading','TweaksPlanNote','TweakChecklistActions','TweakRecovery','TweakRecoveryHeading','TweakRecoveryEmpty','TweakRecoveryItems',
    'RoutineCleanupNote','PeriodicCleanupNote','SystemRepairNote',
    'TestRunHeading','PrimaryConditionFields','TestConditions','CreativeNote','TestToolsHeading',
    'UpdateControlsHeading','UpdateControlsNote','UpdateStatusHeading','UpdateStatusNote','LinkEditorHeading','LinkActions') {
    $ui[$name] = $window.FindName($name)
}
$startupLabPath = Join-Path $PSScriptRoot 'lab\Start-StartupLab.ps1'
$startupTargetPath = Join-Path $PSScriptRoot 'lab\Find-StartupLabTarget.ps1'
$cleanupLabPath = Join-Path $PSScriptRoot 'lab\Start-CleanupLab.ps1'
if ($CleanupLabCase -and ![IO.File]::Exists($cleanupLabPath)) { throw 'Cleanup lab package required.' }
$resources = @{}
foreach ($language in 'en','ar') {
    $resources[$language] = Read-BarqJsonInput (Join-Path $PSScriptRoot "ui\$language.json")
}
$script:language = Read-BarqLanguage $DataRoot
$script:status = 'Ready'
$script:statusMark = 'Idle'
$script:result = $null
$script:inspection = $null
$script:maintenance = $null
$script:maintenanceKind = ''
$script:evidencePath = ''
$script:work = $null
$script:async = $null
$script:workAction = ''
$sections = 'Apps','Tweaks','Maintenance','Tests','Updates','Links'
$sectionIcons = @{Apps=0xECAA; Tweaks=0xE9E9; Maintenance=0xE90F; Tests=0xE9D9; Updates=0xE895; Links=0xE71B}
$script:section = 'Apps'
$script:scrollPage = $false
$script:renderedDetails = ''
$script:links = $null
$script:cleanupQualification = $null
$script:startupReviewTarget = $null
$script:startupQualification = $null
$script:gameMode = $null
$wingetCatalogPath = Join-Path $PSScriptRoot 'WingetCatalog.ps1'
$wingetCatalog = @(& $wingetCatalogPath)
$appIconDirectory = Join-Path $PSScriptRoot 'ui\app-icons'
foreach ($package in $wingetCatalog) {
    $icon = $null
    $iconPath = Join-Path $appIconDirectory ($package.id + '.png')
    if ([IO.File]::Exists($iconPath)) {
        try {
            $stream = [IO.File]::OpenRead($iconPath)
            try {
                $icon = [Windows.Media.Imaging.BitmapFrame]::Create($stream, 'PreservePixelFormat', 'OnLoad')
                $icon.Freeze()
            } finally { $stream.Dispose() }
        } catch {
            $icon = $null
            Write-BarqError $DataRoot 'LoadAppIcon' $_.Exception
        }
    }
    $package | Add-Member -NotePropertyName icon -NotePropertyValue $icon
}
$wingetQueue = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$wingetListFilter = 'Barq (*.barq-apps.json)|*.barq-apps.json|JSON (*.json)|*.json'
$script:wingetWindow = $null
$ui.WingetCategory.SelectedIndex = 0
$ui.WingetPackage.ItemsSource = $wingetCatalog
$ui.WingetPackage.SelectedIndex = 0
$portableToolsPath = Join-Path $PSScriptRoot 'PortableTools.ps1'
$ui.PortableTool.ItemsSource = @(& $portableToolsPath)
$ui.PortableTool.SelectedIndex = 0
$obsProfilePath = Join-Path $PSScriptRoot 'ObsRecordingProfile.ps1'
$obsScenesPath = Join-Path $PSScriptRoot 'ObsSceneCollection.ps1'
$script:obsProfileSource = ''
$tweakCatalog = (Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'lib\Barq.Tweaks.psd1')).Entries
$tweakOrder = @($tweakCatalog.Id)
$script:tweakSelection = [Collections.Generic.HashSet[string]]::new()
$script:tweakResults = @{}
$script:tweakHandoffPaths = @{}
$script:tweakQueue = [Collections.Generic.Queue[string]]::new()
$script:tweakCurrent = ''
$script:tweakBaseline = $null
$fullTweakRecoveryRoot = Get-BarqDataRoot
$fullTweakFollowUpDataRoot = $DataRoot

$choices = [ordered]@{
    scenario=@('Diagnostics','PrivateCreative'); durationSeconds=$null
    intendedTweak=@('Unspecified','GameMode','FortniteGraphics','PowerPlans','BackgroundRecording','XboxStartup','Hags')
    rendering=@('Unknown','Performance','DirectX11','DirectX12'); fpsCap=$null
    refreshHz=$null; displayMode=@('Unknown','Fullscreen','WindowedFullscreen','Windowed')
    width=$null; height=$null; vSync=@('Unknown','Off','On')
    workload=@('Unknown','GameOnly','OBSRecording','OBSStreaming','OBSandLIVEStudio')
    networkLink=@('Unknown','Ethernet','WiFi'); inputDevice=@('Unknown','MouseKeyboard','ControllerWired','ControllerWireless')
    epicEndpoint=@('Off','Bahrain','Mumbai','Virginia','Germany','Tokyo','Sydney','SaoPaulo')
}
$fields = @{}
$labels = @{}
foreach ($key in $choices.Keys) {
    $panel = [Windows.Controls.StackPanel]::new()
    $panel.Margin = '0,0,8,6'
    $labels[$key] = [Windows.Controls.Label]::new()
    $labels[$key].Padding = '0,0,0,4'
    $labels[$key].FontSize = 12
    $labelText = [Windows.Controls.TextBlock]::new()
    $labelText.TextWrapping = 'Wrap'
    $labels[$key].Content = $labelText
    $null = $panel.Children.Add($labels[$key])
    if ($choices[$key]) {
        $field = [Windows.Controls.ComboBox]::new()
        foreach ($code in $choices[$key]) {
            $item = [Windows.Controls.ComboBoxItem]::new()
            $item.Tag = $code
            $null = $field.Items.Add($item)
        }
        $field.SelectedIndex = 0
    } else {
        $field = [Windows.Controls.TextBox]::new()
        $field.FlowDirection = 'LeftToRight'
        if ($key -eq 'durationSeconds') { $field.Text = '30' }
    }
    $fields[$key] = $field
    $labels[$key].Target = $field
    $null = $panel.Children.Add($field)
    $group = if ($key -in 'scenario','durationSeconds') { $ui.PrimaryConditionFields } else { $ui.ConditionFields }
    $null = $group.Children.Add($panel)
}
foreach ($key in 'warmedUp','matchedSetup') {
    $field = [Windows.Controls.CheckBox]::new()
    $field.Margin = '0,6,0,2'
    $label = [Windows.Controls.TextBlock]::new()
    $label.TextWrapping = 'Wrap'
    $field.Content = $label
    $fields[$key] = $field
    $null = $ui.Confirmations.Children.Add($field)
}

function Get-Text([string]$Key) {
    $value = Get-BarqProperty $resources[$script:language] $Key
    if ($null -ne $value) { return $value }
    return $Key
}

function Update-NavigationFilter {
    $query = $ui.NavigationSearch.Text.Trim()
    $matchCount = 0
    foreach ($section in $sections) {
        $tab = $ui[$section + 'Tab']
        $match = !$query -or ([string]$tab.Header).IndexOf($query, [StringComparison]::CurrentCultureIgnoreCase) -ge 0
        $tab.Visibility = if ($match) {'Visible'} else {'Collapsed'}
        if ($match) { $matchCount++ }
    }
    $ui.NavigationEmpty.Visibility = if ($matchCount) {'Collapsed'} else {'Visible'}
}

function Update-CatalogViewport {
    $available = $ui.InputsScroll.ActualHeight - $ui.AppsToolbar.ActualHeight - $ui.WingetFilters.ActualHeight - 22
    $ui.WingetPackage.MaxHeight = if ($script:scrollPage) {225} else {[Math]::Max(140, $available)}
}

function Update-WorkspaceLayout([double]$Width, [double]$Height) {
    $compact = $Width -lt 960
    $stacked = $Width -lt 755
    $scrollPage = $compact -or $Height -lt 655
    $script:scrollPage = $scrollPage
    $dock = if ($compact) {'Top'} else {'Left'}
    [Windows.Controls.DockPanel]::SetDock($ui.NavigationShell, $dock)
    $ui.Navigation.TabStripPlacement = $dock
    $ui.NavigationShell.Width = if ($compact) {[double]::NaN} else {211}
    $ui.NavigationShell.BorderThickness = if ($compact) {'0,0,0,1'} else {'0,0,1,0'}
    $ui.NavigationShell.Padding = if ($compact) {'13,8,13,4'} else {'13,14'}
    $ui.NavigationSearch.HorizontalAlignment = if ($compact) {'Left'} else {'Stretch'}
    $ui.NavigationSearch.Width = if ($compact) {240} else {[double]::NaN}
    $ui.WorkspaceContent.Margin = if ($compact) {'20,12,20,14'} else {'24,19,24,20'}
    $ui.WorkspaceHeading.Margin = if ($compact) {'0,0,0,12'} else {'0,0,0,19'}
    $ui.WorkspaceScroll.VerticalScrollBarVisibility = if ($scrollPage) {'Auto'} else {'Disabled'}
    $ui.InputsScroll.VerticalScrollBarVisibility = if ($scrollPage) {'Disabled'} else {'Auto'}
    $ui.DetailsScroll.VerticalScrollBarVisibility = $ui.InputsScroll.VerticalScrollBarVisibility
    Update-CatalogViewport
    $ui.CompactDetails.Visibility = if ($stacked) {'Visible'} else {'Collapsed'}
    $ui.WorkspacePanels.ColumnDefinitions[1].Width = if ($stacked) {'0'} else {'16'}
    $ui.WorkspacePanels.ColumnDefinitions[2].Width = if ($stacked) {'0'} else {'1*'}
    $ui.WorkspacePanels.RowDefinitions[0].Height = if ($scrollPage) {'Auto'} else {'*'}
    $ui.WorkspacePanels.RowDefinitions[1].Height = if ($stacked) {'16'} else {'0'}
    $ui.WorkspacePanels.RowDefinitions[2].Height = if ($stacked) {'Auto'} else {'0'}
    [Windows.Controls.Grid]::SetRow($ui.DetailsPanel, $(if ($stacked) {2} else {0}))
    [Windows.Controls.Grid]::SetColumn($ui.DetailsPanel, $(if ($stacked) {0} else {2}))
}

function Start-WorkspaceTransition {
    $property = [Windows.UIElement]::OpacityProperty
    if (!$window.Tag) { $ui.WorkspaceHeading.BeginAnimation($property, $null); return }
    $reveal = [Windows.Media.Animation.DoubleAnimationUsingKeyFrames]::new()
    $reveal.FillBehavior = 'Stop'
    $null = $reveal.KeyFrames.Add([Windows.Media.Animation.DiscreteDoubleKeyFrame]::new(0.64,[Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::Zero)))
    $spline = [Windows.Media.Animation.KeySpline]::new(0.23, 1, 0.32, 1)
    $keyTime = [Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds(145))
    $null = $reveal.KeyFrames.Add([Windows.Media.Animation.SplineDoubleKeyFrame]::new(1,$keyTime,$spline))
    $ui.WorkspaceHeading.BeginAnimation($property, $reveal)
}

function Show-QueueFeedback {
    if (!$window.Tag -or !$ui.AppQueue.IsVisible) { return }
    $settle = [Windows.Media.Animation.DoubleAnimation]::new(1.14, 1, [Windows.Duration]::new([TimeSpan]::FromMilliseconds(150)), 'Stop')
    $settle.EasingFunction = [Windows.Media.Animation.CubicEase]::new()
    $settle.EasingFunction.EasingMode = 'EaseOut'
    $transform = $ui.QueueCount.RenderTransform
    $transform.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $settle)
    $transform.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $settle)
}

function Update-StatusMark([bool]$Busy) {
    $mark = if ($Busy) { 'Busy' }
        elseif ($script:status -in 'Saved','Observed','CleanupReady','StartupReady','HagsReady','UpdateInspectionReady','LinkSaved') { 'Success' }
        elseif ($script:status -eq 'Error') { 'Error' }
        else { 'Idle' }
    if ($mark -eq $script:statusMark) { return }
    $ui[$script:statusMark + 'StatusMark'].Visibility = 'Collapsed'
    $ui[$mark + 'StatusMark'].Visibility = 'Visible'
    $script:statusMark = $mark
    if ($mark -eq 'Success' -and $window.Tag) {
        $draw = [Windows.Media.Animation.DoubleAnimation]::new(8, 0, [Windows.Duration]::new([TimeSpan]::FromMilliseconds(185)), 'Stop')
        $ui.SuccessStatusMark.BeginAnimation([Windows.Shapes.Shape]::StrokeDashOffsetProperty, $draw)
    }
}

function Add-Finding([string]$Label, [string]$Value, [switch]$Technical, [switch]$Heading) {
    $line = [Windows.Controls.TextBlock]::new()
    $line.TextWrapping = 'Wrap'
    $line.Margin = '0,3,0,3'
    if ($Heading) { $line.FontSize = 16; $line.FontWeight = 'SemiBold'; $line.Margin = '0,9,0,4' }
    $null = $line.Inlines.Add([Windows.Documents.Run]::new($Label))
    if ($Value) {
        $null = $line.Inlines.Add([Windows.Documents.Run]::new('  '))
        $run = [Windows.Documents.Run]::new($Value)
        if ($Technical) { $run.FlowDirection = 'LeftToRight'; $run.FontFamily = 'Consolas' }
        $null = $line.Inlines.Add($run)
    }
    $null = $ui.Findings.Children.Add($line)
}

function Add-TweakButton([string]$Label,$Data,[scriptblock]$Click) {
    $button = [Windows.Controls.Button]::new()
    $button.HorizontalAlignment = 'Left'
    $button.Margin = '0,3,0,3'
    $button.Content = $Label
    $button.Tag = $Data
    $button.Add_Click($Click)
    $null = $ui.Findings.Children.Add($button)
}

function Show-Inspection($Inspection) {
    Add-Finding (Get-Text 'Platform') "$($Inspection.windowsBuild).$($Inspection.windowsRevision)  $($Inspection.architecture)" -Technical
    if ($Inspection.powerPlan) { Add-Finding (Get-Text 'Power') $Inspection.powerPlan -Technical }
    else { Add-Finding (Get-Text 'Power') (Get-Text $Inspection.powerPlanStatus) }
}

function Update-TweakSelectionControls {
    $count = $script:tweakSelection.Count
    $ui.ReviewTweaks.IsEnabled = $count -gt 0
    $ui.ReviewTweaks.Content = if ($count) {(Get-Text 'ReviewSelectedTweaks') -f $count} else {Get-Text 'ReviewTweaks'}
    $ui.ClearTweaks.IsEnabled = $ui.ReviewTweaks.IsEnabled
}

function Show-Results {
    $ui.Findings.Children.Clear()
    if ($script:maintenanceKind -eq 'Section') {
        if ($script:section -ne 'Links' -or !$script:links -or !$script:links.items.Count) {
            Add-Finding (Get-Text ($script:section + 'Details')) ''
        }
        return
    }
    if ($script:maintenanceKind -eq 'InspectUpdate') {
        $snapshot = $script:maintenance
        $restartKey = if ($snapshot.restartStatus -ne 'Observed') { $snapshot.restartStatus }
                      elseif ($snapshot.restartRequired) { 'UpdateRestartYes' }
                      else { 'UpdateRestartNo' }
        Add-Finding (Get-Text 'UpdateRestart') (Get-Text $restartKey)
        Add-Finding (Get-Text 'UpdateRecent') '' -Heading
        if ($snapshot.historyStatus -ne 'Observed') {
            Add-Finding (Get-Text $snapshot.historyStatus) ''
        } elseif (!$snapshot.history.Count) {
            Add-Finding (Get-Text 'UpdateHistoryEmpty') ''
        } else {
            foreach ($entry in $snapshot.history) {
                Add-Finding '' $entry.title -Technical
                $operationKey = switch ($entry.operation) { 1 {'UpdateInstall'} 2 {'UpdateUninstall'} default {'Unknown'} }
                $resultKey = switch ($entry.result) {
                    0 {'UpdateNotStarted'} 1 {'UpdateInProgress'} 2 {'UpdateSucceeded'}
                    3 {'UpdatePartial'} 4 {'UpdateFailed'} 5 {'UpdateAborted'} default {'Unknown'}
                }
                Add-Finding ("{0} · {1}" -f (Get-Text $operationKey),(Get-Text $resultKey)) ($entry.dateUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm')) -Technical
            }
        }
        return
    }
    if ($script:maintenanceKind -eq 'FullTweak') {
        Add-Finding (Get-Text 'FullTweakHint') ''
        $lastCategory = ''
        foreach ($entry in @('Competitive','Advanced','Experimental','Troubleshooting' | ForEach-Object {
            $category = $_
            $tweakCatalog | Where-Object {$_.Category -eq $category}
        })) {
            if ($entry.Category -ne $lastCategory) {
                Add-Finding (Get-Text ('TweakCategory' + $entry.Category)) '' -Heading
                $lastCategory = $entry.Category
            }
            $option = $entry.Id
            $check = [Windows.Controls.CheckBox]::new()
            $check.Margin = '0,5,0,5'
            $check.Content = Get-Text $entry.Label
            $check.Tag = $option
            $check.IsChecked = $script:tweakSelection.Contains($option)
            $check.Add_Checked({
                param($sender,$eventArgs)
                $null = $script:tweakSelection.Add([string]$sender.Tag)
                Update-TweakSelectionControls
            })
            $check.Add_Unchecked({
                param($sender,$eventArgs)
                $null = $script:tweakSelection.Remove([string]$sender.Tag)
                Update-TweakSelectionControls
            })
            $null = $ui.Findings.Children.Add($check)
            if ($script:tweakResults.ContainsKey($option)) { Add-Finding (Get-Text $script:tweakResults[$option]) '' }
        }
        $followUp = @(Get-BarqFullTweakFollowUp $fullTweakFollowUpDataRoot $fullTweakRecoveryRoot)
        $ui.TweakRecoveryItems.Children.Clear()
        $ui.TweakRecoveryItems.Visibility = if ($followUp.Count) {'Visible'} else {'Collapsed'}
        $ui.TweakRecoveryEmpty.Visibility = if ($followUp.Count) {'Collapsed'} else {'Visible'}
        foreach ($entry in $followUp) {
            $button = [Windows.Controls.Button]::new()
            $button.HorizontalAlignment = 'Left'
            $button.Tag = $entry.target
            $button.Content = (Get-Text $entry.label) -f (Get-Text $entry.target)
            $button.Add_Click({
                param($sender,$eventArgs)
                Open-TweakById ([string]$sender.Tag)
            })
            $null = $ui.TweakRecoveryItems.Children.Add($button)
        }
        return
    }
    if ($script:maintenanceKind -eq 'XboxStartup') {
        Add-Finding (Get-Text 'XboxStartup') (Get-Text $script:maintenance.state) -Heading
        if ($script:maintenance.version) { Add-Finding 'Microsoft.GamingApp' $script:maintenance.version -Technical }
        if ($script:maintenance.hasRecovery) { Add-Finding (Get-Text 'XboxStartupRecoveryAvailable') '' }
        Show-TweakBaseline 'XboxStartup'
        Add-Finding (Get-Text 'XboxStartupNative') ''
        return
    }
    if ($script:maintenanceKind -eq 'ObsScenes') {
        Add-Finding (Get-Text 'ObsScenes') '' -Heading
        if (!$script:maintenance) { Add-Finding (Get-Text 'ObsSceneInput') ''; return }
        Add-Finding (Get-Text 'ObsSceneCount') $script:maintenance.sceneCount -Technical
        Add-Finding (Get-Text 'ObsSceneAssetCount') $script:maintenance.assetCount -Technical
        foreach ($issue in $script:maintenance.issues) { Add-Finding (Get-Text $issue.code) $issue.detail -Technical }
        if ($script:status -eq 'ObsScenePrepared') {
            Add-Finding (Get-Text 'ObsNewName') $script:maintenance.name -Technical
            Add-Finding (Get-Text 'ObsSceneImportHint') $script:maintenance.path -Technical
        } else { Add-Finding (Get-Text 'ObsSceneExcluded') '' }
        return
    }
    if ($script:maintenanceKind -eq 'ObsProfiles') {
        Add-Finding (Get-Text 'ObsProfiles') '' -Heading
        if ($script:maintenance -and $script:maintenance.status -in 'ObsPreviewed','ObsPrepared') {
            Add-Finding (Get-Text 'ObsOutputMode') 'Simple' -Technical
            Add-Finding (Get-Text 'ObsFormat') $script:maintenance.format -Technical
            Add-Finding (Get-Text 'ObsQuality') (Get-Text ('ObsQuality' + $script:maintenance.quality))
            Add-Finding (Get-Text 'ObsEncoder') $script:maintenance.encoder -Technical
            if ($script:maintenance.encoder -eq 'nvenc') { Add-Finding (Get-Text 'ObsNvenc') '' }
            if ($script:maintenance.status -eq 'ObsPrepared') {
                Add-Finding (Get-Text 'ObsNewName') $script:maintenance.name -Technical
                Add-Finding (Get-Text 'ObsImportHint') ''
            }
        } else { Add-Finding (Get-Text 'ObsInputHint') '' }
        return
    }
    if ($script:maintenanceKind -eq 'PortableTools') {
        $tool = $ui.PortableTool.SelectedItem
        Add-Finding $tool.name '' -Heading
        if ($tool.mode -eq 'Local') {
            Add-Finding (Get-Text 'PortableReviewedVersion') $tool.version -Technical
            Add-Finding (Get-Text 'PortableChooseInfo') $tool.file -Technical
        } elseif ($tool.mode -eq 'Bundled') {
            Add-Finding (Get-Text 'PortableBundledVersion') $tool.version -Technical
        } else {
            Add-Finding (Get-Text 'PortablePageInfo') ''
        }
        if ($tool.id -ceq 'WizTree') { Add-Finding (Get-Text 'PortableWizTreeLicense') '' }
        if ($script:status -eq 'PortableHelp') { Add-Finding '' $script:maintenance.text -Technical }
        return
    }
    if ($script:maintenanceKind -eq 'WingetCatalog') {
        if ($ui.WingetPackage.SelectedItem) { Add-Finding (Get-Text 'WingetInfo') '' }
        else { Add-Finding (Get-Text 'WingetSelectPackage') '' }
        return
    }
    if ($script:maintenanceKind -in 'ExplorerOptions','TaskbarOptions') {
        Add-Finding (Get-Text $script:maintenanceKind) '' -Heading
        foreach ($option in $script:maintenance) {
            Add-Finding (Get-Text ('Explorer' + $option.setting)) (Get-Text ('Explorer' + $option.state))
        }
        $native = if ($script:maintenanceKind -eq 'TaskbarOptions') {'TaskbarNative'} else {'ExplorerNative'}
        Add-Finding (Get-Text $native) ''
        return
    }
    if ($script:maintenanceKind -eq 'WindowsColors') {
        Add-Finding (Get-Text 'WindowsColors') (Get-Text ('Colors' + $script:maintenance.mode)) -Heading
        Add-Finding (Get-Text 'ColorsWindows') (Get-Text ('Colors' + $script:maintenance.windows))
        Add-Finding (Get-Text 'ColorsApps') (Get-Text ('Colors' + $script:maintenance.apps))
        if ($script:maintenance.hasRecovery) { Add-Finding (Get-Text 'ColorsBackupAvailable') '' }
        return
    }
    if ($script:maintenanceKind -eq 'Hags') {
        Add-Finding (Get-Text 'Hags') '' -Heading
        foreach ($adapter in $script:maintenance.adapters) {
            Add-Finding '' "$($adapter.name)  $($adapter.driverModel)" -Technical
            $state = if ($null -eq $adapter.enabled) {'HagsStateUnknown'} elseif ($adapter.enabled) {'HagsOn'} else {'HagsOff'}
            Add-Finding (Get-Text 'HagsEffective') (Get-Text $state)
            if ($adapter.driverSupport) { Add-Finding (Get-Text 'HagsDriverSupport') $adapter.driverSupport -Technical }
        }
        if ($script:maintenance.status -ne 'Observed') { Add-Finding (Get-Text $script:maintenance.status) '' }
        if ($null -ne $script:maintenance.savedOverride) {
            Add-Finding (Get-Text 'HagsSaved') "HwSchMode=$($script:maintenance.savedOverride)" -Technical
        }
        $tracking = $script:maintenance.tracking
        $original = @(Get-BarqProperty $tracking.original 'effective')
        if ($original.Count) {
            $states = $original | ForEach-Object { if ($_ -eq $true) {Get-Text 'HagsOn'} else {Get-Text 'HagsOff'} }
            Add-Finding (Get-Text 'HagsOriginal') ($states -join ' / ')
        }
        if ($tracking.testTarget) {
            Add-Finding (Get-Text 'HagsTestTarget') (Get-Text ('Hags' + $tracking.testTarget))
        }
        Add-Finding (Get-Text $tracking.status) ''
        if ($tracking.targetResult) { Add-Finding (Get-Text $tracking.targetResult) '' }
        Add-Finding (Get-Text 'HagsNative') ''
        return
    }
    if ($script:maintenanceKind -eq 'PowerPlans') {
        Add-Finding (Get-Text 'PowerPlans') '' -Heading
        $active = $script:maintenance.plans | Where-Object id -EQ $script:maintenance.active | Select-Object -First 1
        if ($active) { Add-Finding (Get-Text 'ActivePowerPlan') "$($active.name)  $($active.id)" -Technical }
        elseif ($script:maintenance.active) { Add-Finding (Get-Text 'ActivePowerPlan') $script:maintenance.active -Technical }
        else { Add-Finding (Get-Text 'ActivePowerPlan') (Get-Text $script:maintenance.status) }
        if ($script:maintenance.plans.Count) {
            Add-Finding (Get-Text 'InstalledPowerPlans') '' -Heading
            foreach ($plan in $script:maintenance.plans) { Add-Finding '' "$($plan.name)  $($plan.id)" -Technical }
        }
        if ($script:maintenance.hasRecovery) { Add-Finding (Get-Text 'PowerPlanRecoveryAvailable') '' }
        foreach ($choice in @($script:maintenance.choices | Where-Object { $_ -ne 'Balanced' })) {
            Add-TweakButton ((Get-Text 'TweakApplyChoice') -f (Get-Text "Plan$choice")) $choice {
                param($sender,$eventArgs)
                $target = [string]$sender.Tag
                if (Confirm-BarqAction 'PowerPlans' 'PowerPlanSelect' (Get-Text "Plan$target")) { Update-PowerPlan 'Apply' $target }
                else { Set-TweakResult 'PowerPlans' 'TweakCancelled'; Update-Window }
            }
        }
        return
    }
    if ($script:maintenanceKind -eq 'FortniteGraphics') {
        Add-Finding (Get-Text 'FortniteGraphics') '' -Heading
        Add-Finding (Get-Text 'GraphicsPreference') (Get-Text ('Graphics' + $script:maintenance.preference))
        if ($script:maintenance.executable) { Add-Finding '' $script:maintenance.executable -Technical }
        Add-Finding (Get-Text 'GraphicsAdapters') ''
        if ($script:maintenance.adapterStatus -eq 'Observed') {
            foreach ($adapter in $script:maintenance.adapters) { Add-Finding '' $adapter -Technical }
        } else { Add-Finding (Get-Text 'GraphicsAdaptersUnavailable') '' }
        if ($script:maintenance.hasRecovery) { Add-Finding (Get-Text 'GraphicsRecoveryAvailable') '' }
        if ($script:maintenance.canApply) { Add-LegacyTweakPreview 'FortniteGraphics' ('Graphics' + $script:maintenance.preference) }
        Show-TweakBaseline 'FortniteGraphics'
        Add-Finding (Get-Text 'GraphicsNative') ''
        return
    }
    if ($script:maintenanceKind -eq 'BackgroundRecording') {
        Add-Finding (Get-Text 'BackgroundRecording') '' -Heading
        Add-Finding (Get-Text 'RecordingPreference') (Get-Text ('Recording' + $script:maintenance.preference))
        Add-Finding (Get-Text 'RecordingFeature') (Get-Text ('Recording' + $script:maintenance.gameRecording))
        Add-Finding (Get-Text 'RecordingPolicy') (Get-Text ('CapturePolicy' + $script:maintenance.policy))
        if ($script:maintenance.hasRecovery) { Add-Finding (Get-Text 'RecordingRecoveryAvailable') '' }
        if ($script:maintenance.canDisable) { Add-LegacyTweakPreview 'BackgroundRecording' 'On' }
        Add-Finding (Get-Text 'RecordingNative') ''
        return
    }
    if ($script:maintenanceKind -eq 'GameMode') {
        Add-Finding (Get-Text 'GameMode') '' -Heading
        Add-Finding (Get-Text ('GameMode' + $script:gameMode.state)) ''
        if ($script:gameMode.canApply) { Add-LegacyTweakPreview 'GameMode' ('GameMode' + $script:gameMode.state) }
        if (!$script:gameMode.canApply -and !$script:gameMode.canRestore -and $script:gameMode.state -ne 'On') {
            Add-Finding (Get-Text 'GameModeNative') ''
        }
        if ($script:gameMode.hasRecovery) { Add-Finding (Get-Text 'GameModeBackupAvailable') '' }
        return
    }
    $catalogItem = $tweakCatalog | Where-Object {$_.Id -eq $script:maintenanceKind}
    if ($catalogItem) { Show-CatalogTweak $catalogItem; return }
    if ($script:maintenance) {
        Add-Finding (Get-Text $script:maintenanceKind) '' -Heading
        Add-Finding (Get-Text 'LocalReview') ''
        if ($script:maintenanceKind -eq 'CleanupPreview') {
            $size = $script:maintenance.logicalBytes
            Add-Finding (Get-Text 'CleanupCandidates') "$($script:maintenance.count) | $size B" -Technical
            Add-Finding ((Get-Text 'CleanupAgeSummary') -f $script:maintenance.minimumAgeDays) ''
            if ($script:maintenance.scanLimitReached) {
                Add-Finding ((Get-Text 'CleanupScanLimit') -f $script:maintenance.scannedEntries) ''
            } else {
                Add-Finding (Get-Text $script:maintenance.status) ''
            }
            if ($script:maintenance.sample.Count) {
                Add-Finding ((Get-Text 'CleanupSample') -f $script:maintenance.sample.Count) '' -Heading
                foreach ($file in $script:maintenance.sample) {
                    Add-Finding '' ("{0} B   {1}" -f $file.logicalBytes,$file.relativePath) -Technical
                }
            }
        } else {
            $allEntries = @($script:maintenance.sections.PSObject.Properties | ForEach-Object { $_.Value.entries })
            $protected = @($allEntries | Where-Object protection -eq 'Protected')
            $unknown = @($allEntries | Where-Object protection -eq 'Unknown')
            Add-Finding (Get-Text 'ProtectedStartupItems') "$($protected.Count)" -Technical
            Add-Finding (Get-Text 'UnknownStartupItems') "$($unknown.Count)" -Technical
            foreach ($section in $script:maintenance.sections.PSObject.Properties) {
                Add-Finding (Get-Text $section.Name) (Get-Text $section.Value.status)
                Add-Finding '' "$($section.Value.entries.Count)" -Technical
            }
            $tasks = @($script:maintenance.sections.ScheduledTasks.entries)
            if ($tasks.Count) {
                $blockedDemand = @($tasks | Where-Object demandStart -eq 'Enabled').Count
                $unknownDemand = @($tasks | Where-Object demandStart -eq 'Unknown').Count
                Add-Finding (Get-Text 'TaskDemandEnabled') "$blockedDemand" -Technical
                Add-Finding (Get-Text 'TaskDemandUnknown') "$unknownDemand" -Technical
            }
        }
        return
    }
    if ($script:inspection) { Show-Inspection $script:inspection; return }
    if (!$script:result) { Add-Finding (Get-Text 'NoVisit') ''; return }
    $visit = $script:result.visit
    $intendedTweak = Get-BarqProperty $visit.before.conditions 'intendedTweak'
    if ($intendedTweak -and $intendedTweak -cne 'Unspecified') {
        Add-Finding (Get-Text 'VisitIntendedTweak') (Get-Text $intendedTweak)
    }
    if ($visit.after) {
        Add-Finding (Get-Text $visit.comparison.status) '' -Heading
        foreach ($reason in $visit.comparison.blockers) { Add-Finding (Get-Text $reason) '' }
        $changes = @(Get-BarqProperty $visit.comparison 'tweakChanges')
        if ($changes.Count) {
            $labels = @{
                gameMode='GameMode'; fortniteGpuPreference='GraphicsPreference'; powerPlan='ActivePowerPlan'
                backgroundRecording='RecordingPreference'; xboxStartupState='XboxStartup'; hagsState='HagsEffective'
            }
            $names = foreach ($change in $changes) { Get-Text $labels[$change] }
            Add-Finding (Get-Text 'ObservedTweakChanges') ($names -join ' / ')
        }
        $delta = $visit.comparison.frameDeltas
        if ($delta) { Add-Finding '' "P50 $($delta.p50Ms) | P95 $($delta.p95Ms) | P99 $($delta.p99Ms) ms" -Technical }
        Add-Finding (Get-Text $visit.comparison.gainStatus) ''
    }
    foreach ($side in 'before','after') {
        $capture = Get-BarqProperty $visit $side
        if (!$capture) { continue }
        Add-Finding '' $side.ToUpperInvariant() -Technical -Heading
        $savedTweaks = Get-BarqProperty $capture 'savedTweaks'
        if ($savedTweaks) {
            $mode = Get-BarqProperty $savedTweaks 'gameMode'
            $gpu = Get-BarqProperty $savedTweaks 'fortniteGpuPreference'
            $recording = Get-BarqProperty $savedTweaks 'backgroundRecording'
            $xboxState = Get-BarqProperty $savedTweaks 'xboxStartupState'
            $xboxVersion = Get-BarqProperty $savedTweaks 'xboxAppVersion'
            $hags = Get-BarqProperty $savedTweaks 'hagsState'
            if ($mode) { Add-Finding (Get-Text 'GameMode') (Get-Text $(if ($mode -eq 'Default') {'GameModeDefault'} else {$mode})) }
            if ($gpu) { Add-Finding (Get-Text 'GraphicsPreference') (Get-Text ('Graphics' + $gpu)) }
            if ($recording) { Add-Finding (Get-Text 'RecordingPreference') (Get-Text ('Recording' + $recording)) }
            if ($xboxState) { Add-Finding (Get-Text 'XboxStartup') (Get-Text $xboxState) }
            if ($xboxVersion) { Add-Finding 'Microsoft.GamingApp' $xboxVersion -Technical }
            if ($hags) { Add-Finding (Get-Text 'HagsEffective') (Get-Text $hags) }
        }
        Add-Finding (Get-Text $capture.summary.causeStatus) '' -Heading
        Add-Finding (Get-Text $capture.summary.priority) ''
        Add-Finding (Get-Text $capture.summary.nextTest) ''
        $frames = $capture.frames
        if ($frames.status -eq 'Observed') {
            Add-Finding (Get-Text 'Frames') "P50 $($frames.p50Ms) | P95 $($frames.p95Ms) | P99 $($frames.p99Ms) | Max $($frames.maxMs) ms" -Technical
            Add-Finding (Get-Text 'Spikes') "$($frames.spikeCount) / $($frames.sampleCount) (>= $($frames.spikeThresholdMs) ms)" -Technical
        } else { Add-Finding (Get-Text 'Frames') (Get-Text $frames.status) }
        foreach ($key in 'gateway','epic') {
            $probe = Get-BarqProperty $capture $key
            Add-Finding (Get-Text $key) (Get-Text $probe.status)
            if ($null -ne (Get-BarqProperty $probe 'sent')) {
                Add-Finding '' "$($probe.replies)/$($probe.sent) | Loss $($probe.lossPct)% | P95 $($probe.p95Ms) ms" -Technical
            }
        }
        if ($capture.boot.status -eq 'Observed') { Add-Finding (Get-Text 'Boot') "$($capture.boot.totalMs) ms | $($capture.boot.ageHours) h ago" -Technical }
        else { Add-Finding (Get-Text 'Boot') (Get-Text $capture.boot.status) }
        foreach ($process in $capture.processes) {
            Add-Finding '' "$($process.role)  CPU $($process.meanCpuPct)%  RAM $($process.peakWorkingSetMiB) MiB" -Technical
        }
        if (!$capture.processes.Count) { Add-Finding (Get-Text 'Processes') (Get-Text 'Missing') }
        $game = $capture.evidence.gameNet
        Add-Finding (Get-Text 'GameNet') (Get-Text $game.status)
        if ($game.status -eq 'OperatorReported') { Add-Finding '' "$($game.pingMs) ms | UP $($game.uploadLossPct)% | DOWN $($game.downloadLossPct)%" -Technical }
        $obs = $capture.evidence.obs
        if ($null -ne $obs.rendering.totalFrames) { Add-Finding (Get-Text 'ObsRender') "$($obs.rendering.missedFrames) / $($obs.rendering.totalFrames)" -Technical }
        else { Add-Finding (Get-Text 'ObsRender') (Get-Text 'Unavailable') }
        if ($null -ne $obs.encoding.totalFrames) { Add-Finding (Get-Text 'ObsEncode') "$($obs.encoding.skippedFrames) / $($obs.encoding.totalFrames)" -Technical }
        else { Add-Finding (Get-Text 'ObsEncode') (Get-Text 'Unavailable') }
        $response = $capture.evidence.responsiveness
        foreach ($item in @(@('ReportRate','controllerReportRateHz','Hz'),@('ButtonPc','buttonToPcMs','ms'),
            @('InstrumentedPc','instrumentedPcMs','ms'),@('Physical','physicalInputToScreenMs','ms'))) {
            $value = Get-BarqProperty $response $item[1]
            if ($null -ne $value) { Add-Finding (Get-Text $item[0]) "$value $($item[2])" -Technical }
            else { Add-Finding (Get-Text $item[0]) (Get-Text 'Unavailable') }
        }
        if ($response.physicalMethod) { Add-Finding (Get-Text $response.physicalMethod) '' }
        if ($null -ne $capture.evidence.sensors.gpuTemperatureC) {
            Add-Finding (Get-Text 'Sensor') "$($capture.evidence.sensors.gpuTemperatureC) C" -Technical
        }
        Show-Inspection $capture.inspect
    }
}

function Get-ActiveReportPath {
    if ($script:maintenanceKind -in 'ObsProfiles','ObsScenes','FullTweak','XboxStartup','Section','InspectUpdate') { return '' }
    if ($script:maintenanceKind -in 'GameMode','BackgroundRecording','FortniteGraphics','PowerPlans','Hags','WindowsColors','ExplorerOptions','TaskbarOptions','WingetCatalog','PortableTools') { return '' }
    if ($script:maintenanceKind -eq 'CleanupPreview') { return $script:maintenance.planPath }
    if ($script:maintenanceKind -eq 'StartupReview') { return $script:maintenance.reportPath }
    if ($script:result) { return $script:result.path }
    return ''
}

function Update-Window {
    $ui.Layout.FlowDirection = if ($script:language -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
    $window.Title = Get-Text 'Title'
    $ui.TitleText.Text = $window.Title
    foreach ($name in 'Lead','Numbers','RoutineCleanup','PeriodicCleanup','SystemRepair','TweaksGamingGroup','TweaksXboxGroup','TweaksWindowsGroup',
        'TweaksPlanHeading','TweaksPlanNote','RoutineCleanupNote','PeriodicCleanupNote','SystemRepairNote','TestRunHeading',
        'TestToolsHeading','UpdateControlsHeading','UpdateControlsNote','UpdateStatusHeading','UpdateStatusNote','LinkEditorHeading',
        'PortableCatalogHint','QueueHeading') { $ui[$name].Text = Get-Text $name }
    $ui.CreativeNote.Text = Get-Text 'Hint'
    $ui.ConditionsTitle.Text = Get-Text ($script:section + 'Tab')
    $ui.PageIcon.Text = [string][char]$sectionIcons[$script:section]
    $ui.Hint.Text = Get-Text ($script:section + 'Hint')
    $ui.ResultsTitle.Text = Get-Text $(switch ($script:section) {
        'Apps' { if ($script:maintenanceKind -eq 'PortableTools') {'PortableTools'} else {'SelectedApp'} }
        'Tweaks' { if ($script:maintenanceKind -eq 'FullTweak') {'TweakChecklistHeading'} else {'ActionDetails'} }
        'Tests' {'Results'}
        'Links' {'SavedLinks'}
        default {'ActionDetails'}
    })
    $ui.TestConditions.Header = Get-Text 'TestConditions'
    [Windows.Automation.AutomationProperties]::SetName($ui.Language,(Get-Text 'LanguageLabel'))
    $showLinks = $script:section -eq 'Links'
    $ui.LinkNameLabel.Content = Get-Text 'LinkNameLabel'
    $ui.LinkAddressLabel.Content = Get-Text 'LinkAddressLabel'
    [Windows.Automation.AutomationProperties]::SetName($ui.LinkList,(Get-Text 'SavedLinks'))
    $ui.LinkList.Visibility = if ($showLinks -and $script:links -and $script:links.items.Count) {'Visible'} else {'Collapsed'}
    $ui.LinkActions.Visibility = $ui.LinkList.Visibility
    $ui.LinkSave.IsEnabled = $showLinks -and $null -ne $script:links
    $ui.LinkNew.IsEnabled = $ui.LinkSave.IsEnabled
    $ui.LinkOpen.IsEnabled = $ui.LinkSave.IsEnabled -and $null -ne $ui.LinkList.SelectedItem
    $ui.LinkRemove.IsEnabled = $ui.LinkOpen.IsEnabled
    foreach ($section in $sections) {
        $tab = $ui[$section + 'Tab']
        $tab.Header = Get-Text ($section + 'Tab')
        [Windows.Automation.AutomationProperties]::SetName($tab, $tab.Header)
        $ui[$section + 'Panel'].Visibility = if ($section -ceq $script:section) {'Visible'} else {'Collapsed'}
    }
    $ui.NavigationPlaceholder.Text = Get-Text 'NavigationSearch'
    $ui.NavigationEmpty.Text = Get-Text 'NavigationEmpty'
    [Windows.Automation.AutomationProperties]::SetName($ui.NavigationSearch, $ui.NavigationPlaceholder.Text)
    Update-NavigationFilter
    foreach ($key in 'Before','After','Compare','Inspect','Evidence','Clear','Open','Folder','CleanupPreview','WindowsStorage','ShaderCache','WindowsIntegrity','StartupReview','StartupLab','CleanupLab',
        'GameMode','GameModeSettings','GameModeApply','GameModeRestore','BackgroundRecording','OpenCaptures','DisableRecording','RestoreRecording','FortniteGraphics','OpenGraphics',
        'PowerPlans','OpenPowerOptions','ApplyBalanced','RestorePowerPlan','Hags','OpenHagsSettings','SaveHagsBaseline','RefreshHags',
        'WindowsColors','OpenWindowsColors','ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark','ColorsRestore',
        'ExplorerOptions','OpenExplorer','ExplorerRestoreExtensions','ExplorerRestoreHiddenItems',
        'TaskbarOptions','OpenTaskbar','ExplorerRestoreTaskbarAlignment','ExplorerRestoreTaskView','WingetCatalog','WingetCheck','WingetInstall',
        'PortableTools','PortablePage','ObsProfiles','ObsScenes','ObsOpenFolder','WingetUninstall',
        'InstalledApps','StorageSense','RepairWindows','ScanWindowsImage','OpenWindowsUpdate','InspectUpdate','OpenUpdateHistory','OpenUpdateAdvanced',
        'WingetQueueClear','WingetBatchInstall','WingetQueueOpen','WingetQueueSave','GamingPreset','ClearTweaks','LinkSave','LinkNew','LinkOpen','LinkRemove',
        'FullTweak','XboxStartup','OpenXboxStartup','DisableXboxStartup','RestoreXboxStartup','CopyFortnitePath','ApplyGraphics','RestoreGraphics','RefreshTweak','ReviewTweaks','NextTweak','CompactDetails') {
        $ui[$key].Content = Get-Text $key
    }
    foreach ($key in $choices.Keys) {
        $labels[$key].Content.Text = Get-Text $key
        [Windows.Automation.AutomationProperties]::SetName($fields[$key], (Get-Text $key))
        if ($choices[$key]) {
            foreach ($item in $fields[$key].Items) { $item.Content = Get-Text $item.Tag }
        }
    }
    foreach ($key in 'warmedUp','matchedSetup') { $fields[$key].Content.Text = Get-Text $key }
    $ui.Status.Text = Get-Text $script:status
    $busy = $null -ne $script:work
    Update-StatusMark $busy
    $ui.Navigation.IsEnabled = !$busy
    $ui.NavigationSearch.IsEnabled = !$busy
    $ui.CleanupAgeLabel.Content = Get-Text 'CleanupAgeLabel'
    foreach ($item in $ui.CleanupAge.Items) { $item.Content = (Get-Text 'CleanupAgeChoice') -f $item.Tag }
    foreach ($name in 'CleanupAge','StorageSense','ScanWindowsImage','RepairWindows','OpenWindowsUpdate','InspectUpdate','OpenUpdateHistory','OpenUpdateAdvanced') { $ui[$name].IsEnabled = !$busy }
    $ui.CleanupAge.IsEnabled = $ui.CleanupAge.IsEnabled -and !$CleanupLabCase
    $showTweak = !$busy -and $script:maintenanceKind -eq 'FullTweak'
    $showGraphics = !$busy -and $script:maintenanceKind -eq 'FortniteGraphics'
    $showXbox = !$busy -and $script:maintenanceKind -eq 'XboxStartup'
    $ui.FullTweak.IsEnabled = !$busy
    $ui.GamingPreset.IsEnabled = !$busy
    $ui.XboxStartup.IsEnabled = !$busy
    $ui.ReviewTweaks.Visibility = if ($showTweak) {'Visible'} else {'Collapsed'}
    $ui.ClearTweaks.Visibility = $ui.ReviewTweaks.Visibility
    $ui.TweakChecklistActions.Visibility = $ui.ReviewTweaks.Visibility
    $ui.TweakRecovery.Visibility = $ui.ReviewTweaks.Visibility
    $ui.TweakRecoveryHeading.Text = Get-Text 'FullTweakFollowUp'
    $ui.TweakRecoveryEmpty.Text = Get-Text 'FullTweakNoFollowUp'
    if ($showTweak) { Update-TweakSelectionControls }
    else { $ui.ReviewTweaks.IsEnabled = $false; $ui.ClearTweaks.IsEnabled = $false }
    $ui.NextTweak.Visibility = if (!$busy -and $script:tweakQueue.Count -gt 0 -and $script:tweakCurrent -eq $script:maintenanceKind) {'Visible'} else {'Collapsed'}
    $ui.OpenXboxStartup.Visibility = if ($showXbox -and $script:maintenance.registered) {'Visible'} else {'Collapsed'}
    $ui.DisableXboxStartup.Visibility = if ($showXbox -and $script:maintenance.canDisable) {'Visible'} else {'Collapsed'}
    $ui.RestoreXboxStartup.Visibility = if ($showXbox -and $script:maintenance.canRestore) {'Visible'} else {'Collapsed'}
    $ui.CopyFortnitePath.Visibility = if ($showGraphics -and $script:maintenance.executable) {'Visible'} else {'Collapsed'}
    $ui.ApplyGraphics.Visibility = if ($showGraphics -and $script:maintenance.canApply) {'Visible'} else {'Collapsed'}
    $ui.RestoreGraphics.Visibility = if ($showGraphics -and $script:maintenance.hasRecovery) {'Visible'} else {'Collapsed'}
    $ui.RefreshTweak.Visibility = if ($showGraphics -or $showXbox) {'Visible'} else {'Collapsed'}
    $showObs = !$busy -and $script:maintenanceKind -in 'ObsProfiles','ObsScenes'
    $sceneView = $script:maintenanceKind -eq 'ObsScenes'
    $ui.ObsProfiles.IsEnabled = !$busy
    $ui.ObsScenes.IsEnabled = !$busy
    $ui.ObsChoose.Content = Get-Text $(if ($sceneView) {'ObsSceneChoose'} else {'ObsChoose'})
    $ui.ObsPrepare.Content = Get-Text $(if ($sceneView) {'ObsScenePrepare'} else {'ObsPrepare'})
    $ui.ObsChoose.Visibility = if ($showObs) {'Visible'} else {'Collapsed'}
    $ui.ObsPrepare.Visibility = if ($showObs -and $script:status -in 'ObsPreviewed','ObsScenePreviewed') {'Visible'} else {'Collapsed'}
    $ui.ObsOpenFolder.Visibility = if ($showObs -and $script:status -in 'ObsPrepared','ObsScenePrepared') {'Visible'} else {'Collapsed'}
    $showWinget = !$busy -and $script:maintenanceKind -eq 'WingetCatalog'
    foreach ($name in 'WingetFilters','WingetCheck','WingetInstall','WingetUninstall','WingetQueueToggle','WingetQueueOpen','AppQueue') {
        $ui[$name].Visibility = if ($showWinget) {'Visible'} else {'Collapsed'}
    }
    foreach ($name in 'WingetCheck','WingetInstall','WingetUninstall','WingetQueueToggle') {
        $ui[$name].IsEnabled = $showWinget -and $null -ne $ui.WingetPackage.SelectedItem
    }
    $package = $ui.WingetPackage.SelectedItem
    $ui.AppSelection.Visibility = if ($showWinget -and $package) {'Visible'} else {'Collapsed'}
    $ui.AppIcon.Source = if ($package) { $package.icon } else { $null }
    $ui.AppName.Text = if ($package) {[char]0x200E + $package.name + [char]0x200E} else {''}
    $ui.AppIdentity.Text = if ($package) {[char]0x200E + $package.id + [char]0x200E} else {''}
    $ui.WingetCatalog.Tag = if ($showWinget) {'Active'} else {$null}
    $ui.WingetPackage.Visibility = if ($showWinget -and $ui.WingetPackage.Items.Count) {'Visible'} else {'Collapsed'}
    $ui.WingetMatchCount.Text = (Get-Text 'WingetMatchCount') -f $ui.WingetPackage.Items.Count
    $ui.WingetEmpty.Text = Get-Text 'WingetNoMatch'
    $ui.WingetEmpty.Visibility = if ($showWinget -and !$ui.WingetPackage.Items.Count) {'Visible'} else {'Collapsed'}
    $ui.WingetQueueToggle.Content = Get-Text $(if ($package -and $wingetQueue.Contains($package.id)) {'WingetQueueRemove'} else {'WingetQueueAdd'})
    foreach ($name in 'WingetBatchInstall','WingetQueueClear','WingetQueueSave') {
        $ui[$name].Visibility = if ($showWinget -and $wingetQueue.Count) {'Visible'} else {'Collapsed'}
    }
    if ($showWinget) {
        $ui.QueueCount.Text = [string]$wingetQueue.Count
        $ui.QueueItems.ItemsSource = @($wingetCatalog | Where-Object { $wingetQueue.Contains($_.id) } | ForEach-Object { [char]0x200E + $_.name + [char]0x200E })
        $ui.QueueItems.Visibility = if ($wingetQueue.Count) {'Visible'} else {'Collapsed'}
        $ui.QueueEmpty.Text = Get-Text 'WingetQueueEmpty'
        $ui.QueueEmpty.Visibility = if ($wingetQueue.Count) {'Collapsed'} else {'Visible'}
    }
    $ui.WingetSearchLabel.Content = Get-Text 'WingetSearchLabel'
    foreach ($item in $ui.WingetCategory.Items) { $item.Content = Get-Text $item.Tag }
    [Windows.Automation.AutomationProperties]::SetName($ui.WingetCategory, (Get-Text 'WingetCategory'))
    [Windows.Automation.AutomationProperties]::SetName($ui.WingetPackage, (Get-Text 'WingetCatalog'))
    $showPortable = !$busy -and $script:maintenanceKind -eq 'PortableTools'
    $ui.PortableTools.Tag = if ($showPortable) {'Active'} else {$null}
    $ui.PortableCatalogHint.Visibility = if ($showPortable) {'Visible'} else {'Collapsed'}
    $tool = $ui.PortableTool.SelectedItem
    foreach ($name in 'PortableTool','PortablePage') {
        $ui[$name].Visibility = if ($showPortable) {'Visible'} else {'Collapsed'}
    }
    $ui.PortableRun.Visibility = if ($showPortable -and $tool.mode -ne 'Page') {'Visible'} else {'Collapsed'}
    $ui.PortableGuide.Visibility = if ($showPortable -and $tool.guide) {'Visible'} else {'Collapsed'}
    $ui.PortableRun.Content = Get-Text $(if ($tool.mode -eq 'Bundled') {'PortableCliHelp'} else {'PortableChoose'})
    $ui.PortableGuide.Content = Get-Text $(if ($tool.id -ceq 'WizTree') {'PortableLicense'} else {'PortableUndo'})
    $ui.PortableTools.IsEnabled = !$busy
    [Windows.Automation.AutomationProperties]::SetName($ui.PortableTool, (Get-Text 'PortableTools'))
    $showCleanupReview = $CleanupLabCase -and !$busy -and $script:maintenanceKind -eq 'CleanupPreview' -and
        $script:maintenance.candidates.Count -gt 0
    $ui.CleanupReviewSelection.Visibility = if ($showCleanupReview) {'Visible'} else {'Collapsed'}
    $ui.CleanupReviewSelection.Content = Get-Text 'CleanupReviewSelection'
    $showStartupReview = $script:maintenanceKind -eq 'StartupReview' -and $script:startupReviewTarget -and !$busy
    $ui.StartupReviewSelection.Visibility = if ($showStartupReview) {'Visible'} else {'Collapsed'}
    $ui.StartupReviewSelection.Content = Get-Text 'StartupReviewSelection'
    $showMode = !$busy -and $script:maintenanceKind -eq 'GameMode'
    $ui.GameModeSettings.Visibility = if ($showMode) {'Visible'} else {'Collapsed'}
    $ui.GameModeApply.Visibility = if ($showMode -and $script:gameMode.canApply) {'Visible'} else {'Collapsed'}
    $ui.GameModeRestore.Visibility = if ($showMode -and $script:gameMode.canRestore) {'Visible'} else {'Collapsed'}
    if ($showMode -and $script:gameMode.canApply) {
        $ui.GameModeApply.Content = Get-Text 'GameModeTurnOn'
    }
    $showRecording = !$busy -and $script:maintenanceKind -eq 'BackgroundRecording'
    $ui.OpenCaptures.Visibility = if ($showRecording) {'Visible'} else {'Collapsed'}
    $ui.DisableRecording.Visibility = if ($showRecording -and $script:maintenance.canDisable) {'Visible'} else {'Collapsed'}
    $ui.RestoreRecording.Visibility = if ($showRecording -and $script:maintenance.canRestore) {'Visible'} else {'Collapsed'}
    $ui.OpenGraphics.Visibility = if ($showGraphics) {'Visible'} else {'Collapsed'}
    $showPower = !$busy -and $script:maintenanceKind -eq 'PowerPlans'
    $ui.OpenPowerOptions.Visibility = if ($showPower) {'Visible'} else {'Collapsed'}
    $ui.ApplyBalanced.Visibility = if ($showPower -and $script:maintenance.canApply) {'Visible'} else {'Collapsed'}
    $ui.RestorePowerPlan.Visibility = if ($showPower -and $script:maintenance.canRestore) {'Visible'} else {'Collapsed'}
    $showHags = !$busy -and $script:maintenanceKind -eq 'Hags'
    $ui.OpenHagsSettings.Visibility = if ($showHags) {'Visible'} else {'Collapsed'}
    $ui.RefreshHags.Visibility = if ($showHags) {'Visible'} else {'Collapsed'}
    $ui.SaveHagsBaseline.Visibility = if ($showHags -and $script:maintenance.tracking.canSave) {'Visible'} else {'Collapsed'}
    $hagsTarget = if ($showHags) { $script:maintenance.tracking.availableTarget }
    $ui.PrepareHagsTest.Visibility = if ($hagsTarget) {'Visible'} else {'Collapsed'}
    if ($hagsTarget) {
        $ui.PrepareHagsTest.Content = (Get-Text 'HagsPrepareTest') -f (Get-Text ('Hags' + $hagsTarget))
    }
    $showColors = !$busy -and $script:maintenanceKind -eq 'WindowsColors'
    $ui.OpenWindowsColors.Visibility = if ($showColors) {'Visible'} else {'Collapsed'}
    foreach ($button in 'ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark') {
        $ui[$button].Visibility = if ($showColors -and $script:maintenance.canApply -and !$script:maintenance.hasRecovery) {'Visible'} else {'Collapsed'}
    }
    $ui.ColorsRestore.Visibility = if ($showColors -and $script:maintenance.canApply -and $script:maintenance.hasRecovery) {'Visible'} else {'Collapsed'}
    $showExplorer = !$busy -and $script:maintenanceKind -eq 'ExplorerOptions'
    $showTaskbar = !$busy -and $script:maintenanceKind -eq 'TaskbarOptions'
    $ui.OpenExplorer.Visibility = if ($showExplorer) {'Visible'} else {'Collapsed'}
    $ui.OpenTaskbar.Visibility = if ($showTaskbar) {'Visible'} else {'Collapsed'}
    foreach ($setting in 'Extensions','HiddenItems','TaskbarAlignment','TaskView') {
        $option = if ($showExplorer -or $showTaskbar) { $script:maintenance | Where-Object setting -CEQ $setting }
        $toggle = $ui['ExplorerToggle' + $setting]
        $restore = $ui['ExplorerRestore' + $setting]
        $toggle.Visibility = if ($option -and $option.canApply -and !$option.hasRecovery) {'Visible'} else {'Collapsed'}
        $restore.Visibility = if ($option -and $option.canApply -and $option.hasRecovery) {'Visible'} else {'Collapsed'}
        if ($option) {
            $verb = Get-ExplorerOptionTarget $option
            $toggle.Content = Get-Text ('Explorer' + $verb + $setting)
        }
    }
    foreach ($key in 'Before','Inspect','Open','Evidence','Clear','CleanupPreview','WindowsStorage','ShaderCache','WindowsIntegrity','StartupReview','StartupLab','CleanupLab','GameMode','BackgroundRecording','FortniteGraphics','PowerPlans','Hags','WindowsColors','ExplorerOptions','TaskbarOptions','WingetCatalog') { $ui[$key].IsEnabled = !$busy }
    $ui.After.IsEnabled = !$busy -and $null -ne $script:result -and $null -eq $script:result.visit.after
    $ui.Compare.IsEnabled = !$busy -and $null -ne $script:result
    $activePath = Get-ActiveReportPath
    $ui.Open.Visibility = if ($script:section -eq 'Tests') {'Visible'} else {'Collapsed'}
    $ui.Folder.Visibility = if ($activePath -or $script:section -eq 'Tests') {'Visible'} else {'Collapsed'}
    $ui.Folder.IsEnabled = [bool]$activePath
    $ui.ReportPath.Text = $activePath
    $ui.ReportPath.Visibility = if ($activePath) {'Visible'} else {'Collapsed'}
    $ui.EvidenceName.Text = if ($script:evidencePath) {[IO.Path]::GetFileName($script:evidencePath)} else {''}
    if ($script:renderedDetails -ne $script:maintenanceKind) {
        $ui.DetailsScroll.ScrollToTop()
        $script:renderedDetails = $script:maintenanceKind
    }
    Show-Results
}

function Set-ConditionFields($Conditions) {
    foreach ($key in $choices.Keys) {
        $value = Get-BarqProperty $Conditions $key
        if ($key -eq 'intendedTweak' -and !$value) { $value = 'Unspecified' }
        if ($choices[$key]) {
            $fields[$key].SelectedItem = $fields[$key].Items | Where-Object Tag -CEQ $value | Select-Object -First 1
        } else {
            $fields[$key].Text = if ($value -gt 0 -or ($key -eq 'fpsCap' -and $value -eq 0)) {
                $value.ToString([Globalization.CultureInfo]::InvariantCulture)
            } else {''}
        }
    }
    $fields.warmedUp.IsChecked = $false
    $fields.matchedSetup.IsChecked = $false
}

function Get-ConditionFields {
    $values = @{}
    foreach ($key in $choices.Keys) {
        $values[$key] = if ($choices[$key]) { $fields[$key].SelectedItem.Tag } else { $fields[$key].Text }
    }
    foreach ($key in 'warmedUp','matchedSetup') { $values[$key] = [bool]$fields[$key].IsChecked }
    ConvertTo-BarqConditions $values
}

$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(180)
$timer.Add_Tick({
    if (!$script:async -or !$script:async.IsCompleted) { return }
    $timer.Stop()
    try {
        $output = $script:work.EndInvoke($script:async)
        # The Startup inventory can return a complete report with a denied provider.
        if ($output.Count -ne 1 -or ($script:work.HadErrors -and $script:workAction -ne 'StartupReview')) {
            throw 'Background operation failed.'
        }
        $value = $output[0]
        $script:maintenance = $null
        $script:maintenanceKind = ''
        $script:startupReviewTarget = $null
        if ($script:workAction -in 'CleanupPreview','StartupReview','Hags','InspectUpdate') {
            $script:maintenance = $value
            $script:maintenanceKind = $script:workAction
            $script:status = switch ($script:workAction) {
                'CleanupPreview' { 'CleanupReady' }
                'StartupReview' { 'StartupReady' }
                'Hags' { 'HagsReady' }
                'InspectUpdate' { 'UpdateInspectionReady' }
            }
            if ($script:workAction -eq 'StartupReview' -and [IO.File]::Exists($startupTargetPath)) {
                try { $script:startupReviewTarget = & $startupTargetPath -Report $value }
                catch { Write-BarqError $DataRoot 'StartupReviewSelection' $_.Exception }
            }
        } elseif ($script:workAction -eq 'Inspect') {
            $script:inspection = $value
            $script:status = 'Observed'
        } else {
            $script:inspection = $null
            $script:result = $value
            $script:status = 'Saved'
            $script:evidencePath = ''
        }
    } catch {
        Write-BarqError $DataRoot $script:workAction $_.Exception
        $script:status = 'Error'
    } finally {
        $script:work.Dispose()
        $script:work = $null
        $script:async = $null
        Update-Window
    }
})

function Start-Work([string]$Action) {
    try {
        $script:workAction = $Action
        if ($Action -in 'Before','After') { $conditions = Get-ConditionFields }
        $script:work = [PowerShell]::Create()
        if ($Action -eq 'Inspect') { $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'Inspect.ps1')) }
        elseif ($Action -eq 'CleanupPreview') {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'SmartCleanup.ps1')).AddParameter('DataRoot',$DataRoot)
            $null = $script:work.AddParameter('MinimumAgeDays',[int]$ui.CleanupAge.SelectedItem.Tag)
            if ($CleanupLabCase) {
                $null = $script:work.AddParameter('HyperVGuest').AddParameter('NormalTempLab').AddParameter('LabCase',$CleanupLabCase)
            }
        } elseif ($Action -eq 'StartupReview') {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'StartupInspect.ps1')).AddParameter('DataRoot',$DataRoot).AddParameter('SaveReport')
        } elseif ($Action -eq 'Hags') {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'Hags.ps1')).AddParameter('DataRoot',$DataRoot)
        } elseif ($Action -eq 'InspectUpdate') {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'WindowsUpdate.ps1'))
        } else {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'Measure.ps1')).AddParameter('Action',$Action).
                AddParameter('Conditions',$conditions).AddParameter('EvidencePath',$script:evidencePath).AddParameter('DataRoot',$DataRoot)
            if ($Action -eq 'After') { $null = $script:work.AddParameter('VisitPath',$script:result.path) }
        }
        $script:async = $script:work.BeginInvoke()
        $script:status = if ($Action -in 'Before','After') {'Busy'} else {'Reviewing'}
        $timer.Start()
    } catch {
        if ($script:work) { $script:work.Dispose(); $script:work = $null }
        Write-BarqError $DataRoot $Action $_.Exception
        $script:status = 'Error'
    }
    Update-Window
}

function Open-Json([string]$Filter) {
    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Filter = $Filter
    $dialog.CheckFileExists = $true
    if ($dialog.ShowDialog($window)) { return $dialog.FileName }
}

function Show-Visit([string]$Path, [switch]$RestoreConditions) {
    try {
        $script:result = & (Join-Path $PSScriptRoot 'Measure.ps1') -Action Compare -VisitPath $Path -DataRoot $DataRoot
        $script:inspection = $null
        $script:maintenance = $null
        $script:maintenanceKind = ''
        if ($RestoreConditions) { Set-ConditionFields $script:result.visit.before.conditions; $script:evidencePath = '' }
        $script:status = 'Loaded'
    } catch {
        Write-BarqError $DataRoot 'OpenVisit' $_.Exception
        $script:status = 'Error'
    }
    Update-Window
}

$ui.Language.SelectedIndex = if ($script:language -eq 'ar') {1} else {0}
$ui.Language.Add_SelectionChanged({
    $script:language = $ui.Language.SelectedItem.Tag
    try { Write-BarqLanguage $DataRoot $script:language }
    catch { $script:status = 'PreferenceError'; Write-BarqError $DataRoot 'Language' $_.Exception }
    Update-Window
})
$ui.Before.Add_Click({ Start-Work 'Before' })
$ui.After.Add_Click({ Start-Work 'After' })
$ui.Inspect.Add_Click({ Start-Work 'Inspect' })
$ui.CleanupPreview.Add_Click({ Start-Work 'CleanupPreview' })
function Open-BarqSettings([string]$Destination,[string]$Operation) {
    try {
        $launch = [Diagnostics.ProcessStartInfo]::new($Destination)
        $launch.UseShellExecute = $true
        $started = [Diagnostics.Process]::Start($launch)
        if ($started) { $started.Dispose() }
        $script:status = $Operation + 'Opened'
    } catch {
        $script:status = 'SettingsOpenError'
        Write-BarqError $DataRoot $Operation $_.Exception
    }
    Update-Window
}
$ui.WindowsStorage.Add_Click({
    $destination = if ([Environment]::OSVersion.Version.Build -ge 22000) {'ms-settings:storagerecommendations'} else {'ms-settings:storagesense'}
    Open-BarqSettings $destination 'WindowsStorage'
})
$ui.InstalledApps.Add_Click({ Open-BarqSettings 'ms-settings:appsfeatures' 'InstalledApps' })
$ui.StorageSense.Add_Click({ Open-BarqSettings 'ms-settings:storagesense' 'StorageSense' })
$ui.OpenWindowsUpdate.Add_Click({ Open-BarqSettings 'ms-settings:windowsupdate' 'OpenWindowsUpdate' })
$ui.InspectUpdate.Add_Click({ Start-Work 'InspectUpdate' })
$ui.OpenUpdateHistory.Add_Click({ Open-BarqSettings 'ms-settings:windowsupdate-history' 'OpenUpdateHistory' })
$ui.OpenUpdateAdvanced.Add_Click({ Open-BarqSettings 'ms-settings:windowsupdate-options' 'OpenUpdateAdvanced' })
function Confirm-BarqAction([string]$Title,[string]$Question,[string]$Subject,[string]$Details) {
    $options = if ($script:language -eq 'ar') {
        [Windows.MessageBoxOptions]::RtlReading -bor [Windows.MessageBoxOptions]::RightAlign
    } else { [Windows.MessageBoxOptions]::None }
    $caption = Get-Text $Title
    if ($Subject) { $caption = "$caption ($Subject)" }
    $message = Get-Text $Question
    if ($Details) { $message += "`n`n" + $Details }
    $confirmation = [Windows.MessageBox]::Show($window,$message,$caption,
        [Windows.MessageBoxButton]::YesNo,[Windows.MessageBoxImage]::Question,[Windows.MessageBoxResult]::No,$options)
    return $confirmation -eq [Windows.MessageBoxResult]::Yes
}

function Sync-BarqLinkSelection {
    $link = $ui.LinkList.SelectedItem
    $ui.LinkName.Text = if ($link) { $link.name } else { '' }
    $ui.LinkAddress.Text = if ($link) { $link.url } else { '' }
}

function Show-BarqLinkList([int]$SelectedIndex) {
    $ui.LinkList.ItemsSource = if ($script:links) { ,$script:links.items } else { $null }
    $ui.LinkList.SelectedIndex = $SelectedIndex
    Sync-BarqLinkSelection
}

function Update-BarqLinkList([switch]$Remove) {
    if (!$script:links) { return }
    $index = $ui.LinkList.SelectedIndex
    $entries = [Collections.Generic.List[object]]::new()
    $entries.AddRange($script:links.items)
    if ($Remove) {
        if ($index -lt 0) { return }
        $entries.RemoveAt($index)
        $index = -1
    } else {
        try { $link = ConvertTo-BarqLink $ui.LinkName.Text $ui.LinkAddress.Text }
        catch { $script:status = 'LinkInvalid'; Update-Window; return }
        if ($index -ge 0) { $entries[$index] = $link }
        else { $entries.Add($link); $index = $entries.Count - 1 }
    }
    try {
        $script:links = Write-BarqLinks $DataRoot $script:links.revision $entries.ToArray()
        Show-BarqLinkList $index
        $script:status = if ($Remove) {'LinkRemoved'} else {'LinkSaved'}
    } catch {
        $script:status = 'LinksSaveError'
        Write-BarqError $DataRoot 'SaveLinks' $_.Exception
    }
    Update-Window
}

$ui.LinkList.Add_SelectionChanged({ Sync-BarqLinkSelection; Update-Window })
$ui.LinkNew.Add_Click({ $ui.LinkList.SelectedIndex = -1; Sync-BarqLinkSelection; $null = $ui.LinkName.Focus() })
$ui.LinkSave.Add_Click({ Update-BarqLinkList })
$ui.LinkRemove.Add_Click({
    $link = $ui.LinkList.SelectedItem
    if ($link -and (Confirm-BarqAction 'LinkRemove' 'LinkRemoveQuestion' $link.name)) { Update-BarqLinkList -Remove }
})
$ui.LinkOpen.Add_Click({
    $link = $ui.LinkList.SelectedItem
    if (!$link) { return }
    try {
        $address = (ConvertTo-BarqLink $link.name $link.url).url
        $launch = [Diagnostics.ProcessStartInfo]::new($address)
        $launch.UseShellExecute = $true
        $browser = [Diagnostics.Process]::Start($launch)
        if ($browser) { $browser.Dispose() }
        $script:status = 'LinkOpened'
    } catch {
        $script:status = 'LinkOpenError'
        Write-BarqError $DataRoot 'OpenLink' $_.Exception
    }
    Update-Window
})

$ui.WingetCatalog.Add_Click({
    $script:maintenanceKind = 'WingetCatalog'
    $script:status = 'WingetReady'
    Update-Window
})
$ui.WingetPackage.Add_SelectionChanged({
    if ($script:maintenanceKind -eq 'WingetCatalog') {
        $script:status = 'WingetReady'
        Update-Window
        $ui.DetailsScroll.ScrollToTop()
    }
})
function Filter-WingetCatalog {
    $category = $ui.WingetCategory.SelectedItem.Tag
    $query = $ui.WingetSearch.Text.Trim()
    $selected = $ui.WingetPackage.SelectedItem
    $matches = @($wingetCatalog | Where-Object {
        ($category -eq 'AppAll' -or $_.category -eq $category) -and
        ($_.name.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or
         $_.id.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0)
    })
    $ui.WingetPackage.ItemsSource = $matches
    if ($selected -and $selected -in $matches) { $ui.WingetPackage.SelectedItem = $selected }
    elseif ($matches.Count) { $ui.WingetPackage.SelectedIndex = 0 }
    Update-Window
}
$ui.WingetSearch.Add_TextChanged({ Filter-WingetCatalog })
$ui.WingetCategory.Add_SelectionChanged({ Filter-WingetCatalog })
function Open-BarqWinget([string]$Action) {
    if ($script:wingetWindow -and !$script:wingetWindow.HasExited) {
        $script:status = 'WingetWindowActive'
        Update-Window
        return
    }
    if ($Action -eq 'InstallBatch') {
        $packages = @($wingetCatalog | Where-Object { $wingetQueue.Contains($_.id) })
        if (!$packages.Count) { return }
        $confirmed = Confirm-BarqAction 'WingetBatchInstall' 'WingetBatchQuestion' '' ($packages.name -join "`n")
        if (!$confirmed) { return }
        $selection = '-BatchIds "{0}"' -f ($packages.id -join ',')
    } else {
        $package = $ui.WingetPackage.SelectedItem
        if (!$package) { return }
        if ($Action -in 'Install','Uninstall' -and !(Confirm-BarqAction ('Winget' + $Action) ('Winget' + $Action + 'Question') $package.name)) { return }
        $selection = '-Id "{0}"' -f $package.id
    }
    try {
        $system = [Environment]::SystemDirectory
        $shell = Join-Path $system 'WindowsPowerShell\v1.0\powershell.exe'
        $launch = [Diagnostics.ProcessStartInfo]::new($shell)
        $launch.Arguments = '-NoProfile -NoExit -ExecutionPolicy Bypass -File "{0}" -Action {1} {2}' -f $wingetCatalogPath,$Action,$selection
        $launch.WorkingDirectory = $system
        $launch.UseShellExecute = $true
        if ($script:wingetWindow) { $script:wingetWindow.Dispose() }
        $script:wingetWindow = [Diagnostics.Process]::Start($launch)
        $script:status = 'WingetOpened'
    } catch {
        $script:status = 'WingetError'
        Write-BarqError $DataRoot 'WingetCatalog' $_.Exception
    }
    Update-Window
}
$ui.WingetCheck.Add_Click({ Open-BarqWinget 'Check' })
$ui.WingetInstall.Add_Click({ Open-BarqWinget 'Install' })
$ui.WingetUninstall.Add_Click({ Open-BarqWinget 'Uninstall' })
$ui.WingetQueueToggle.Add_Click({
    $package = $ui.WingetPackage.SelectedItem
    if (!$package) { return }
    if (!$wingetQueue.Add($package.id)) { $null = $wingetQueue.Remove($package.id) }
    Update-Window
    Show-QueueFeedback
})
$ui.WingetQueueClear.Add_Click({ $wingetQueue.Clear(); Update-Window; Show-QueueFeedback })
$ui.WingetBatchInstall.Add_Click({ Open-BarqWinget 'InstallBatch' })
function Import-WingetQueue([string]$Path) {
    try {
        $packages = @(& $wingetCatalogPath -Action ReadList -ListPath $Path)
        foreach ($package in $packages) { $null = $wingetQueue.Add($package.id) }
        $script:status = 'WingetListOpened'
    } catch {
        $script:status = 'WingetListOpenError'
        Write-BarqError $DataRoot 'ReadWinGetList' $_.Exception
    }
    Update-Window
}
$ui.WingetQueueOpen.Add_Click({
    $path = Open-Json $wingetListFilter
    if ($path) { Import-WingetQueue $path }
})
$ui.WingetQueueSave.Add_Click({
    if (!$wingetQueue.Count) { return }
    $dialog = [Microsoft.Win32.SaveFileDialog]::new()
    $dialog.Filter = $wingetListFilter
    $dialog.DefaultExt = '.barq-apps.json'
    $dialog.FileName = 'My Windows apps.barq-apps.json'
    $dialog.OverwritePrompt = $false
    if (!$dialog.ShowDialog($window)) { return }
    try {
        & $wingetCatalogPath -Action SaveList -BatchIds ($wingetQueue -join ',') -ListPath $dialog.FileName
        $script:status = 'WingetListSaved'
    } catch {
        $script:status = 'WingetListSaveError'
        Write-BarqError $DataRoot 'SaveWinGetList' $_.Exception
    }
    Update-Window
})
$ui.PortableTools.Add_Click({
    $script:maintenanceKind = 'PortableTools'
    $script:maintenance = $null
    $script:status = 'PortableReady'
    Update-Window
})
$ui.PortableTool.Add_SelectionChanged({
    if ($script:maintenanceKind -eq 'PortableTools') {
        $script:maintenance = $null
        $script:status = 'PortableReady'
        Update-Window
    }
})
function Invoke-PortableTool([string]$Action) {
    $tool = $ui.PortableTool.SelectedItem
    try {
        $arguments = @{Action=$Action; Id=$tool.id}
        if ($Action -eq 'Run' -and $tool.mode -eq 'Local') {
            $dialog = [Microsoft.Win32.OpenFileDialog]::new()
            $dialog.Title = Get-Text 'PortableChoose'
            $dialog.Filter = "$($tool.file)|$($tool.file)"
            if (!$dialog.ShowDialog($window)) { return }
            $arguments.Path = $dialog.FileName
        }
        $script:maintenance = & $portableToolsPath @arguments
        $script:status = if ($Action -eq 'Run') { $script:maintenance.status } else { 'PortablePageOpened' }
    } catch {
        $script:status = 'PortableError'
        Write-BarqError $DataRoot 'PortableTools' $_.Exception
    }
    Update-Window
}
$ui.PortablePage.Add_Click({ Invoke-PortableTool 'OpenPage' })
$ui.PortableGuide.Add_Click({ Invoke-PortableTool 'OpenGuide' })
$ui.PortableRun.Add_Click({ Invoke-PortableTool 'Run' })
$ui.ObsProfiles.Add_Click({
    $script:maintenanceKind = 'ObsProfiles'
    $script:maintenance = $null
    $script:obsProfileSource = ''
    $script:status = 'ObsReady'
    Update-Window
})
$ui.ObsScenes.Add_Click({
    $script:maintenanceKind = 'ObsScenes'
    $script:maintenance = $null
    $script:obsProfileSource = ''
    $script:status = 'ObsSceneReady'
    Update-Window
})
function Update-ObsProfile([string]$Source,[switch]$Prepare) {
    $isScene = $script:maintenanceKind -eq 'ObsScenes'
    $worker = if ($isScene) {$obsScenesPath} else {$obsProfilePath}
    try {
        if ($Prepare) {
            $script:maintenance = & $worker -Action Prepare -Source $Source -Expected $script:maintenance.selection -DataRoot $DataRoot
        } else {
            $script:obsProfileSource = $Source
            $script:maintenance = & $worker -Source $Source
        }
        $script:status = $script:maintenance.status
    } catch {
        $script:maintenance = $null
        $script:status = if ($isScene) {'ObsSceneError'} else {'ObsProfileError'}
        Write-BarqError $DataRoot $script:maintenanceKind $_.Exception
    }
    Update-Window
}
$ui.ObsChoose.Add_Click({
    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Title = $ui.ObsChoose.Content
    $dialog.Filter = if ($script:maintenanceKind -eq 'ObsScenes') {'OBS JSON|*.json'} else {'OBS basic.ini|basic.ini'}
    if ($dialog.ShowDialog($window)) { Update-ObsProfile $dialog.FileName }
})
$ui.ObsPrepare.Add_Click({
    if ($script:status -in 'ObsPreviewed','ObsScenePreviewed') { Update-ObsProfile $script:obsProfileSource -Prepare }
})
$ui.ObsOpenFolder.Add_Click({
    if ($script:status -in 'ObsPrepared','ObsScenePrepared') {
        $path = $script:maintenance.path
        if ($script:status -eq 'ObsScenePrepared') { $path = Split-Path $path -Parent }
        try { Invoke-Item -LiteralPath $path }
        catch { Write-BarqError $DataRoot 'OpenObsProfileFolder' $_.Exception }
    }
})
$ui.ShaderCache.Add_Click({
    if (Confirm-BarqAction 'ShaderCache' 'ShaderCacheQuestion') { Open-BarqSettings 'ms-settings:storagesense' 'ShaderCache' }
})
function Open-WindowsRepair([string]$Operation) {
    if (!(Confirm-BarqAction $Operation ($Operation + 'Question'))) { return }
    try {
        $system = [Environment]::SystemDirectory
        $launch = [Diagnostics.ProcessStartInfo]::new((Join-Path $system 'cmd.exe'))
        $sfc = Join-Path $system 'sfc.exe'
        $dism = Join-Path $system 'dism.exe'
        $launch.Arguments = switch ($Operation) {
            'RepairWindows' { '/d /k ""{0}" /Online /Cleanup-Image /RestoreHealth && "{1}" /scannow"' -f $dism,$sfc }
            'ScanWindowsImage' { '/d /k ""{0}" /Online /Cleanup-Image /ScanHealth"' -f $dism }
            'WindowsIntegrity' { '/d /k ""{0}" /verifyonly"' -f $sfc }
        }
        $launch.WorkingDirectory = $system
        $launch.UseShellExecute = $true
        $launch.Verb = 'runas'
        $checker = [Diagnostics.Process]::Start($launch)
        if ($checker) { $checker.Dispose() }
        $script:status = $Operation + 'Started'
    } catch {
        $failure = $_.Exception.GetBaseException()
        if ($failure -is [ComponentModel.Win32Exception] -and $failure.NativeErrorCode -eq 1223) {
            $script:status = $Operation + 'Cancelled'
        } else {
            $script:status = $Operation + 'Error'
            Write-BarqError $DataRoot $Operation $_.Exception
        }
    }
    Update-Window
}
$ui.WindowsIntegrity.Add_Click({ Open-WindowsRepair 'WindowsIntegrity' })
$ui.ScanWindowsImage.Add_Click({ Open-WindowsRepair 'ScanWindowsImage' })
$ui.RepairWindows.Add_Click({ Open-WindowsRepair 'RepairWindows' })
function Update-GameMode([string]$Action) {
    $engine = Join-Path $PSScriptRoot 'GameMode.ps1'
    try {
        $script:status = if ($Action -eq 'Apply') {
            (& $engine -Action Apply -Expected $script:gameMode.state -Desired On -Confirm:$false).status
        } elseif ($Action -eq 'Restore') {
            (& $engine -Action Restore -Confirm:$false).status
        } else { 'GameModeReady' }
        $script:gameMode = & $engine
        $script:maintenance = $null
        $script:maintenanceKind = 'GameMode'
    } catch {
        $script:gameMode = [pscustomobject]@{state='Unknown'; canApply=$false; canRestore=$false; hasRecovery=$false}
        $script:maintenance = $null
        $script:maintenanceKind = 'GameMode'
        $script:status = 'GameModeError'
        Write-BarqError $DataRoot 'GameMode' $_.Exception
    }
    if ($Action -ne 'Inspect') { Set-TweakResult 'GameMode' $script:status }
    Update-Window
}
$ui.GameMode.Add_Click({ Update-GameMode 'Inspect' })
$ui.GameModeSettings.Add_Click({
    try { $null = Start-Process 'ms-settings:gaming-gamemode' }
    catch { $script:status = 'GameModeError'; Write-BarqError $DataRoot 'GameModeSettings' $_.Exception; Update-Window }
})
$ui.GameModeApply.Add_Click({
    if (Confirm-BarqAction 'GameMode' 'GameModeConfirmOn') { Update-GameMode 'Apply' }
    else { Set-TweakResult 'GameMode' 'TweakCancelled'; Update-Window }
})
$ui.GameModeRestore.Add_Click({
    if (Confirm-BarqAction 'GameMode' 'TweakConfirmRestore') { Update-GameMode 'Restore' }
    else { Set-TweakResult 'GameMode' 'TweakCancelled'; Update-Window }
})
$ui.BackgroundRecording.Add_Click({ Update-GuidedTweak 'BackgroundRecording' })
$ui.OpenCaptures.Add_Click({
    try { $null = Start-Process 'ms-settings:gaming-gamedvr' }
    catch { $script:status = 'RecordingError'; Write-BarqError $DataRoot 'OpenCaptures' $_.Exception; Update-Window }
})

function Get-TweakBaselinePath([string]$Kind) {
    Join-Path $DataRoot "TweakReview\$Kind.json"
}
function Get-TweakObservation([string]$Kind,$Current) {
    if ($Kind -eq 'XboxStartup') {
        if ($Current.state -cin 'XboxStartupOff','XboxStartupOffByUser','XboxStartupOn') {
            return [pscustomobject]@{state=$Current.state; target='Microsoft.GamingApp_8wekyb3d8bbwe'; token=$Current.state}
        }
    } elseif ($Current.stateToken -and $Current.preference -cin 'WindowsDefault','PowerSaving','HighPerformance') {
        return [pscustomobject]@{state=('Graphics' + $Current.preference); target=$Current.executable; token=$Current.stateToken}
    }
}
function Show-TweakBaseline([string]$Kind) {
    if (!$script:tweakBaseline) { return }
    $current = Get-TweakObservation $Kind $script:maintenance
    if (!$current -or $script:tweakBaseline.target -ine $current.target) {
        Add-Finding (Get-Text 'TweakBaselineUnavailable') ''
        return
    }
    Add-Finding (Get-Text 'TweakOriginal') (Get-Text $script:tweakBaseline.state)
    Add-Finding (Get-Text $(if ($script:tweakBaseline.token -ceq $current.token) {'TweakMatchesOriginal'} else {'TweakDiffersFromOriginal'})) ''
}
function Update-GuidedTweak([string]$Kind) {
    try {
        $script:maintenance = & (Join-Path $PSScriptRoot "$Kind.ps1")
        $script:maintenanceKind = $Kind
        $script:tweakBaseline = $null
        $baselinePath = Get-TweakBaselinePath $Kind
        if ($Kind -in 'XboxStartup','FortniteGraphics' -and [IO.File]::Exists($baselinePath)) {
            try {
                $saved = Read-BarqJsonInput $baselinePath
                if ((Get-BarqProperty $saved 'state') -is [string] -and (Get-BarqProperty $saved 'target') -is [string] -and
                    (Get-BarqProperty $saved 'token') -is [string]) { $script:tweakBaseline = $saved }
            }
            catch { Write-BarqError $DataRoot 'TweakBaseline' $_.Exception }
        }
        $script:status = switch ($Kind) {
            'XboxStartup' { 'XboxStartupReady' }
            'FortniteGraphics' { 'GraphicsReady' }
            'BackgroundRecording' { 'RecordingReady' }
        }
    } catch {
        $script:status = 'TweakError'
        Write-BarqError $DataRoot $Kind $_.Exception
    }
    Update-Window
}
function Save-TweakBaseline([string]$Kind,$Observation) {
    $path = Get-TweakBaselinePath $Kind
    if (!$Observation -or [IO.File]::Exists($path)) { return }
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporary,($Observation | ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
        [IO.File]::Move($temporary,$path)
    } finally { [IO.File]::Delete($temporary) }
    $script:tweakBaseline = $Observation
}
function Open-GuidedTweak([string]$Kind,[string]$Uri) {
    try {
        Update-GuidedTweak $Kind
        if ($script:status -eq 'TweakError') { return }
        Save-TweakBaseline $Kind (Get-TweakObservation $Kind $script:maintenance)
        $null = Start-Process $Uri
        $script:status = 'TweakSettingsOpened'
    } catch { $script:status = 'TweakError'; Write-BarqError $DataRoot $Kind $_.Exception }
    Update-Window
}
$ui.FortniteGraphics.Add_Click({ Update-GuidedTweak 'FortniteGraphics' })
$ui.XboxStartup.Add_Click({ Update-GuidedTweak 'XboxStartup' })
$ui.RefreshTweak.Add_Click({ Update-GuidedTweak $script:maintenanceKind })
$ui.OpenGraphics.Add_Click({ Open-GuidedTweak 'FortniteGraphics' 'ms-settings:display-advancedgraphics' })
$ui.OpenXboxStartup.Add_Click({ Open-GuidedTweak 'XboxStartup' 'ms-settings:startupapps' })
function Invoke-TweakAction([string]$Kind,[string]$Question,[hashtable]$Operation) {
    if (!(Confirm-BarqAction $Kind $Question)) { Set-TweakResult $Kind 'TweakCancelled'; Update-Window; return }
    try {
        $change = & (Join-Path $PSScriptRoot "$Kind.ps1") @Operation -Confirm:$false
        Update-GuidedTweak $Kind
        $script:status = $change.status
    } catch {
        $script:status = 'TweakError'
        Write-BarqError $DataRoot $Kind $_.Exception
    }
    Set-TweakResult $Kind $script:status
    Update-Window
}
$ui.ApplyGraphics.Add_Click({
    Invoke-TweakAction 'FortniteGraphics' 'GraphicsConfirmApply' @{
        Action='Apply'; ExpectedPath=$script:maintenance.executable; ExpectedToken=$script:maintenance.stateToken
    }
})
$ui.RestoreGraphics.Add_Click({ Invoke-TweakAction 'FortniteGraphics' 'GraphicsConfirmRestore' @{Action='Restore'} })
$ui.DisableXboxStartup.Add_Click({
    Invoke-TweakAction 'XboxStartup' 'XboxStartupConfirmDisable' @{Action='Disable'; ExpectedVersion=$script:maintenance.version}
})
$ui.RestoreXboxStartup.Add_Click({ Invoke-TweakAction 'XboxStartup' 'XboxStartupConfirmRestore' @{Action='Restore'} })
$ui.DisableRecording.Add_Click({
    Invoke-TweakAction 'BackgroundRecording' 'RecordingConfirmDisable' @{
        Action='Disable'; ExpectedGameRecording=$script:maintenance.gameRecording; ExpectedPolicy=$script:maintenance.policy
    }
})
$ui.RestoreRecording.Add_Click({ Invoke-TweakAction 'BackgroundRecording' 'RecordingConfirmRestore' @{Action='Restore'} })
$ui.CopyFortnitePath.Add_Click({
    try {
        [Windows.Clipboard]::SetText([string]$script:maintenance.executable)
        $script:status = 'GraphicsPathCopied'
    } catch { $script:status = 'GraphicsError'; Write-BarqError $DataRoot 'CopyFortnitePath' $_.Exception }
    Update-Window
})
$ui.FullTweak.Add_Click({
    $script:tweakQueue.Clear()
    $script:tweakCurrent = ''
    $script:maintenance = $null
    $script:maintenanceKind = 'FullTweak'
    $script:status = 'FullTweakReady'
    Update-Window
})
$ui.GamingPreset.Add_Click({
    $script:tweakSelection.Clear()
    foreach ($item in $tweakCatalog.Where({$_.Category -eq 'Competitive' -and $_.Tier -eq 'Direct'})) {
        try {
            $probe = & (Join-Path $PSScriptRoot ($item.State + '.ps1'))
            if (($item.Id -eq 'BackgroundRecording' -and $probe.canDisable) -or
                ($item.Id -ne 'BackgroundRecording' -and $probe.canApply)) {
                $null = $script:tweakSelection.Add($item.Id)
            }
        } catch { Write-BarqError $DataRoot $item.Id $_.Exception }
    }
    $ui.FullTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $script:status = 'GamingPresetSelected'
    Update-Window
})
$ui.ClearTweaks.Add_Click({
    $script:tweakSelection.Clear()
    $script:status = 'FullTweakReady'
    Update-Window
})
function Open-NextTweak {
    if (!$script:tweakQueue.Count) { return }
    $script:tweakCurrent = $script:tweakQueue.Dequeue()
    Open-TweakById $script:tweakCurrent
}
$ui.ReviewTweaks.Add_Click({
    $script:tweakQueue.Clear()
    foreach ($id in $tweakOrder) {
        if ($script:tweakSelection.Contains($id)) { $script:tweakQueue.Enqueue($id) }
    }
    Open-NextTweak
})
$ui.NextTweak.Add_Click({ Open-NextTweak })
function Set-TweakResult([string]$Id,[string]$Status) {
    $script:tweakResults[$Id] = $Status
    $script:status = $Status
}
function Add-LegacyTweakPreview([string]$Id,[string]$Current) {
    $entry = $tweakCatalog | Where-Object {$_.Id -ceq $Id}
    $transition = '{0} {1} {2}' -f (Get-Text $Current),[char]0x2192,(Get-Text $entry.Target)
    Add-Finding $transition (Get-Text $entry.Restart)
}
function Open-TweakById([string]$Id) {
    $entry = $tweakCatalog | Where-Object {$_.Id -ceq $Id}
    if (!$entry) { return }
    if ($ui.ContainsKey($entry.State) -and $entry.State -ceq $entry.Id) {
        $ui[$entry.State].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        return
    }
    $script:maintenance = $null
    $script:maintenanceKind = $Id
    try {
        $script:maintenance = switch ($entry.State) {
            'Setting' { & (Join-Path $PSScriptRoot 'GamingSetting.ps1') -Id $Id }
            'Ethernet' { & (Join-Path $PSScriptRoot 'EthernetSettings.ps1') -Id $Id }
            'Information' { Get-BarqExperimentState $Id }
        }
        $script:status = 'TweakReady'
    } catch {
        $script:status = 'TweakError'
        Write-BarqError $DataRoot $Id $_.Exception
    }
    Update-Window
}
function Get-BarqExperimentState([string]$Id) {
    switch ($Id) {
        'Scheduling' { $path='SYSTEM\CurrentControlSet\Control\PriorityControl'; $name='Win32PrioritySeparation' }
        'TimerRequests' { $path='SYSTEM\CurrentControlSet\Control\Session Manager\kernel'; $name='GlobalTimerResolutionRequests' }
        default { return }
    }
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($path)
    try {
        if (!$key -or $name -notin $key.GetValueNames()) { return (Get-Text 'TweakAbsent') }
        if ($key.GetValueKind($name) -ne 'DWord') { return (Get-Text 'TweakUnknownState') }
        $value = [int]$key.GetValue($name)
        return ('{0} / 0x{0:X2}' -f $value)
    } finally { if ($key) { $key.Dispose() } }
}
function Invoke-CatalogAction([string]$Id,[string]$Handler,[hashtable]$Arguments,[string]$Subject) {
    $question = switch ($Handler) {
        'SettingApply' { if ($Id -eq 'Mpo') { 'MpoConfirmDisable' } else { 'TweakConfirmApply' } }
        'SettingRestore' { 'TweakConfirmRestore' }
        'StageHandoff' { 'TweakConfirmHandoff' }
        'EthernetApply' { 'EthernetConfirmLocalApply' }
        'EthernetRestore' { 'EthernetConfirmLocalRestore' }
        default { throw 'Unknown catalog action.' }
    }
    if (!(Confirm-BarqAction $Id $question $Subject)) { Set-TweakResult $Id 'TweakCancelled'; Update-Window; return }
    try {
        $result = switch ($Handler) {
            'SettingApply' { & (Join-Path $PSScriptRoot 'GamingSetting.ps1') -Id $Id -Action Apply @Arguments -Confirm:$false }
            'SettingRestore' { & (Join-Path $PSScriptRoot 'GamingSetting.ps1') -Id $Id -Action Restore -Confirm:$false }
            'StageHandoff' { & (Join-Path $PSScriptRoot 'EthernetSettings.ps1') -Id $Id -Action Stage @Arguments }
            'EthernetApply' {
                & (Join-Path $PSScriptRoot 'EthernetSettings.ps1') -Id $Id -Action Apply @Arguments -AtPhysicalConsole -Confirm:$false
            }
            'EthernetRestore' {
                & (Join-Path $PSScriptRoot 'EthernetSettings.ps1') -Id $Id -Action Restore @Arguments -AtPhysicalConsole -Confirm:$false
            }
        }
        $status = $result.status
        if ($status -eq 'EthernetHandoffSaved') { $script:tweakHandoffPaths[$Id] = $result.path }
    } catch [UnauthorizedAccessException] {
        $status = 'TweakDenied'
        Write-BarqError $DataRoot $Id $_.Exception
    } catch {
        $status = 'TweakError'
        Write-BarqError $DataRoot $Id $_.Exception
    }
    Open-TweakById $Id
    Set-TweakResult $Id $status
    Update-Window
}
function Show-CatalogTweak($Entry) {
    Add-Finding (Get-Text $Entry.Label) '' -Heading
    Add-Finding (Get-Text $Entry.Warning) ''
    Add-Finding (Get-Text $Entry.Scope) (Get-Text $Entry.Restart)
    if ($Entry.Category -eq 'Experimental') { Add-Finding (Get-Text 'TweakPerformanceUnproven') '' -Heading }
    $observed = $script:maintenance
    switch ($Entry.State) {
        'Setting' {
            if ($Entry.Target -eq 'PointerPrecision') { $labels = @('Off','On') }
            elseif ($Entry.Target -eq 'SysMain') {
                $labels = @('SysMainStateStopped','SysMainStateRunning')
                if ($observed -and $observed.serviceSummary) { Add-Finding (Get-Text 'SysMainServiceSummary') $observed.serviceSummary -Technical }
            }
            elseif ($Entry.Target -eq 'Mpo') {
                $labels = @('MpoOverrideStored','MpoWindowsDefault')
                Add-Finding (Get-Text 'TweakStoredOnly') ''
                Add-TweakButton (Get-Text 'TweakVendorGuide') $null {
                    try { $null = Start-Process -FilePath 'https://nvidia.custhelp.com/app/answers/detail/a_id/5157/' }
                    catch { Set-TweakResult 'Mpo' 'TweakError'; Update-Window }
                }
            }
            else { $labels = @('TweakPcieLevel0','TweakPcieLevel1','TweakPcieLevel2') }
            if ($observed -and $observed.state) {
                if ($Entry.Target -in 'PcieAc','PcieDc') {
                    Add-Finding (Get-Text 'PowerPlans') $observed.state.target -Technical
                    Add-Finding (Get-Text 'TweakStoredOnly') ''
                }
                $currentLabel = Get-Text $labels[$observed.state.display]
                Add-Finding $currentLabel ''
                if ($observed.canApply) {
                    for ($index = 0; $index -lt $labels.Count; $index++) {
                        if ($index -eq $observed.state.display) { continue }
                        $preview = '{0} {1} {2}' -f $currentLabel,[char]0x2192,(Get-Text $labels[$index])
                        Add-TweakButton ((Get-Text 'TweakApplyChoice') -f $preview) @{
                            id=$Entry.Id; handler=$Entry.Apply; expected=$observed.token; desired=$index; preview=$preview
                        } {
                            param($sender,$eventArgs)
                            $data = $sender.Tag
                            Invoke-CatalogAction $data.id $data.handler @{Expected=$data.expected; Desired=$data.desired} $data.preview
                        }
                    }
                }
                if ($observed.canRestore) {
                    Add-TweakButton (Get-Text 'TweakRestoreChoice') @{id=$Entry.Id; handler=$Entry.Undo} {
                        param($sender,$eventArgs)
                        Invoke-CatalogAction $sender.Tag.id $sender.Tag.handler @{} ''
                    }
                }
            }
            if (!$observed) { Add-Finding (Get-Text 'TweakUnknownState') '' }
            elseif ($observed.reason) { Add-Finding (Get-Text $observed.reason) '' }
        }
        'Ethernet' {
            Add-Finding (Get-Text 'EthernetLocalWriteRule') ''
            if ($script:tweakHandoffPaths.ContainsKey($Entry.Id)) {
                Add-Finding '' $script:tweakHandoffPaths[$Entry.Id] -Technical
            }
            if (!$observed -or !$observed.rows.Count) { Add-Finding (Get-Text 'TweakUnknownState') ''; return }
            if (!$observed.routeKnown) { Add-Finding (Get-Text 'EthernetAmbiguous') '' }
            foreach ($row in $observed.rows) {
                Add-Finding $row.adapter "$($row.description) / $($row.driver)" -Technical
                $current = ($row.values | Where-Object value -CEQ $row.current).label
                if ($row.hasRecovery) { Add-Finding (Get-Text 'EthernetRecoveryAvailable') '' }
                if ($row.canRestore) {
                    Add-TweakButton (Get-Text 'TweakRestoreChoice') @{
                        id=$Entry.Id; handler=$Entry.Undo; expected=$row.token; guid=$row.guid; subject=$row.adapter
                    } {
                        param($sender,$eventArgs)
                        $data = $sender.Tag
                        Invoke-CatalogAction $data.id $data.handler @{Expected=$data.expected; AdapterGuid=$data.guid} $data.subject
                    }
                    continue
                }
                foreach ($option in $row.values | Where-Object value -CNE $row.current) {
                    $preview = '{0} {1} {2}' -f $current,[char]0x2192,$option.label
                    $handler = if ($row.canApply) { $Entry.Apply } else { 'StageHandoff' }
                    $label = if ($row.canApply) { 'EthernetApplyLocal' } else { 'EthernetStage' }
                    Add-TweakButton ((Get-Text $label) -f $preview) @{
                        id=$Entry.Id; handler=$handler; expected=$row.token; desired=$option.value; preview=$preview; guid=$row.guid
                    } {
                        param($sender,$eventArgs)
                        $data = $sender.Tag
                        $arguments = @{Expected=$data.expected; Desired=$data.desired}
                        if ($data.handler -eq 'EthernetApply') { $arguments.AdapterGuid = $data.guid }
                        Invoke-CatalogAction $data.id $data.handler $arguments $data.preview
                    }
                }
            }
        }
        'Guided' {
            $destination = switch ($Entry.Target) {
                'WindowedGames' { 'ms-settings:display-advancedgraphics-default' }
                'Vrr' { 'ms-settings:display-advanced' }
                'UsbSuspend' { 'https://learn.microsoft.com/en-us/windows-hardware/drivers/usbcon/usb-selective-suspend' }
            }
            if ($destination) {
                $label = if ($Entry.Target -eq 'UsbSuspend') {'TweakUsbGuide'} else {'TweakOpenSettings'}
                Add-TweakButton (Get-Text $label) $destination {
                    param($sender,$eventArgs)
                    try { $null = Start-Process -FilePath ([string]$sender.Tag) }
                    catch { Set-TweakResult $script:maintenanceKind 'TweakError'; Update-Window }
                }
            }
        }
        'Information' {
            if ($observed) { Add-Finding '' $observed -Technical }
            if ($Entry.Id -eq 'Scheduling') {
                $pairs = @(26,38,40,42 | ForEach-Object { '{0} = 0x{0:X2}' -f $_ })
                Add-Finding '' ($pairs -join '   ') -Technical
                if ($Entry.Apply -eq 'OpenPerformanceOptions' -and
                    [IO.File]::Exists((Join-Path ([Environment]::SystemDirectory) 'SystemPropertiesPerformance.exe'))) {
                    Add-TweakButton (Get-Text 'OpenPerformanceOptions') $null {
                        try { $null = Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'SystemPropertiesPerformance.exe') }
                        catch { Set-TweakResult 'Scheduling' 'TweakError'; Update-Window }
                    }
                }
            }
        }
    }
}
function Update-PowerPlan([string]$Action,[string]$Target) {
    $engine = Join-Path $PSScriptRoot 'PowerPlan.ps1'
    try {
        $script:status = if ($Action -eq 'ApplyBalanced') {
            (& $engine -Action ApplyBalanced -Expected $script:maintenance.active -Confirm:$false).status
        } elseif ($Action -eq 'Apply') {
            (& $engine -Action Apply -Expected $script:maintenance.active -Desired $Target -Confirm:$false).status
        } elseif ($Action -eq 'Restore') {
            (& $engine -Action Restore -Confirm:$false).status
        } else { 'PowerPlanReady' }
        $script:maintenance = & $engine
        $script:maintenanceKind = 'PowerPlans'
    } catch {
        $script:status = 'PowerPlanError'
        Write-BarqError $DataRoot 'PowerPlan' $_.Exception
    }
    if ($Action -ne 'Inspect') { Set-TweakResult 'PowerPlans' $script:status }
    Update-Window
}
$ui.PowerPlans.Add_Click({ Update-PowerPlan 'Inspect' })
$ui.OpenPowerOptions.Add_Click({
    try { $null = Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'control.exe') -ArgumentList '/name Microsoft.PowerOptions' }
    catch { $script:status = 'PowerPlanError'; Write-BarqError $DataRoot 'OpenPowerOptions' $_.Exception; Update-Window }
})
$ui.ApplyBalanced.Add_Click({
    if (Confirm-BarqAction 'PowerPlans' 'PowerPlanConfirm') { Update-PowerPlan 'ApplyBalanced' }
    else { Set-TweakResult 'PowerPlans' 'TweakCancelled'; Update-Window }
})
$ui.RestorePowerPlan.Add_Click({
    if (Confirm-BarqAction 'PowerPlans' 'TweakConfirmRestore') { Update-PowerPlan 'Restore' }
    else { Set-TweakResult 'PowerPlans' 'TweakCancelled'; Update-Window }
})
$ui.Hags.Add_Click({ Start-Work 'Hags' })
$ui.RefreshHags.Add_Click({ Start-Work 'Hags' })
function Save-HagsReview([string]$Target) {
    try {
        if ($script:maintenance.tracking.status -ne 'HagsNoBaseline' -and
            !(Confirm-BarqAction 'Hags' 'HagsReplaceBaseline')) { return }
        if ($Target) { Save-BarqHagsBaseline $DataRoot $script:maintenance -Target $Target }
        else { Save-BarqHagsBaseline $DataRoot $script:maintenance }
        $script:maintenance.tracking = Get-BarqHagsTracking $DataRoot $script:maintenance
        $script:status = if ($Target) {'HagsTestPrepared'} else {'HagsBaselineSaved'}
    } catch { $script:status = 'HagsBaselineError'; Write-BarqError $DataRoot 'SaveHagsBaseline' $_.Exception }
    Update-Window
}
$ui.SaveHagsBaseline.Add_Click({ Save-HagsReview })
$ui.PrepareHagsTest.Add_Click({ Save-HagsReview $script:maintenance.tracking.availableTarget })
$ui.OpenHagsSettings.Add_Click({
    try { $null = Start-Process 'ms-settings:display-advancedgraphics' }
    catch { $script:status = 'GraphicsError'; Write-BarqError $DataRoot 'OpenHagsSettings' $_.Exception; Update-Window }
})
function Update-WindowsColors([string]$Action,[string]$Mode) {
    $engine = Join-Path $PSScriptRoot 'WindowsColors.ps1'
    try {
        $script:status = if ($Action -eq 'Apply') {
            (& $engine -Action Apply -Mode $Mode -Expected $script:maintenance.expected -Confirm:$false).status
        } elseif ($Action -eq 'Restore') {
            (& $engine -Action Restore -Confirm:$false).status
        } else { 'ColorsReady' }
        $script:maintenance = & $engine
        $script:maintenanceKind = 'WindowsColors'
    } catch { $script:status = 'ColorsError'; Write-BarqError $DataRoot 'WindowsColors' $_.Exception }
    Update-Window
}
$ui.WindowsColors.Add_Click({ Update-WindowsColors 'Inspect' })
$ui.OpenWindowsColors.Add_Click({
    try { $null = Start-Process 'ms-settings:colors' }
    catch { $script:status = 'ColorsError'; Write-BarqError $DataRoot 'OpenWindowsColors' $_.Exception; Update-Window }
})
foreach ($name in 'ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark') {
    $ui[$name].Add_Click({
        param($sender,$eventArgs)
        $mode = [string]$sender.Tag
        if (Confirm-BarqAction 'WindowsColors' ('ColorsConfirm' + $mode)) { Update-WindowsColors 'Apply' $mode }
    })
}
$ui.ColorsRestore.Add_Click({ Update-WindowsColors 'Restore' })
function Get-ExplorerOptionTarget($Option) {
    if ($Option.setting -ceq 'TaskbarAlignment') {
        if ($Option.state -ceq 'Left') { return 'Center' }
        return 'Left'
    }
    if ($Option.state -ceq 'Show') { return 'Hide' }
    return 'Show'
}
function Update-ExplorerOptions([string]$Action,[string]$Setting,[string]$Area) {
    $engine = Join-Path $PSScriptRoot 'ExplorerOptions.ps1'
    if (!$Area) { $Area = if ($script:maintenanceKind -eq 'TaskbarOptions') {'Taskbar'} else {'Explorer'} }
    try {
        $script:status = if ($Action -eq 'Apply') {
            $option = $script:maintenance | Where-Object setting -CEQ $Setting
            $target = Get-ExplorerOptionTarget $option
            (& $engine -Action Apply -Setting $Setting -Value $target -Expected $option.state -Confirm:$false).status
        } elseif ($Action -eq 'Restore') {
            (& $engine -Action Restore -Setting $Setting -Confirm:$false).status
        } elseif ($Area -eq 'Taskbar') { 'TaskbarReady' } else { 'ExplorerReady' }
        $script:maintenance = @(& $engine -Area $Area)
        $script:maintenanceKind = $Area + 'Options'
    } catch { $script:status = 'ExplorerError'; Write-BarqError $DataRoot 'ExplorerOptions' $_.Exception }
    Update-Window
}
$ui.ExplorerOptions.Add_Click({ Update-ExplorerOptions 'Inspect' -Area Explorer })
$ui.TaskbarOptions.Add_Click({ Update-ExplorerOptions 'Inspect' -Area Taskbar })
$ui.OpenExplorer.Add_Click({
    try { $null = Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') }
    catch { $script:status = 'ExplorerError'; Write-BarqError $DataRoot 'OpenExplorer' $_.Exception; Update-Window }
})
$ui.OpenTaskbar.Add_Click({
    try { $null = Start-Process 'ms-settings:taskbar' }
    catch { $script:status = 'ExplorerError'; Write-BarqError $DataRoot 'OpenTaskbar' $_.Exception; Update-Window }
})
foreach ($name in 'ExplorerToggleExtensions','ExplorerToggleHiddenItems','ExplorerToggleTaskbarAlignment','ExplorerToggleTaskView') {
    $ui[$name].Add_Click({ param($sender,$eventArgs) Update-ExplorerOptions 'Apply' $sender.Tag })
}
foreach ($name in 'ExplorerRestoreExtensions','ExplorerRestoreHiddenItems','ExplorerRestoreTaskbarAlignment','ExplorerRestoreTaskView') {
    $ui[$name].Add_Click({ param($sender,$eventArgs) Update-ExplorerOptions 'Restore' $sender.Tag })
}
$ui.CleanupReviewSelection.Add_Click({
    if ($ui.CleanupReviewSelection.Visibility -ne 'Visible' -or $script:work) { return }
    try {
        $script:cleanupQualification = & $cleanupLabPath -Owner $window -Language $script:language -DataRoot $DataRoot `
            -NormalTempCase $CleanupLabCase -NormalTempPreview $script:maintenance -Smoke:([bool]($SmokeDirectory -and $SmokeCleanup))
    } catch {
        Write-BarqError $DataRoot 'CleanupReviewSelection' $_.Exception
        $script:status = 'Error'
    } finally {
        $script:maintenance = $null
        $script:maintenanceKind = ''
        if ($script:status -ne 'Error') { $script:status = 'Ready' }
        Update-Window
    }
})
$ui.StartupReview.Add_Click({ Start-Work 'StartupReview' })
$ui.StartupReviewSelection.Add_Click({
    if ($ui.StartupReviewSelection.Visibility -ne 'Visible' -or $script:work) { return }
    try {
        $script:startupQualification = & $startupLabPath -Owner $window -Language $script:language -DataRoot $DataRoot `
            -SmokeCycle:([bool]($SmokeDirectory -and $SmokeStartupReview))
    } catch {
        Write-BarqError $DataRoot 'StartupReviewSelection' $_.Exception
        $script:status = 'Error'
        Update-Window
    }
})
if ([IO.File]::Exists($startupLabPath)) {
    $ui.StartupLab.Visibility = 'Visible'
    $ui.StartupLab.Add_Click({
        try { & $startupLabPath -Owner $window -Language $script:language -DataRoot $DataRoot }
        catch {
            Write-BarqError $DataRoot 'StartupLab' $_.Exception
            $script:status = 'Error'
            Update-Window
        }
    })
}
$ui.Compare.Add_Click({ Show-Visit $script:result.path })
if ([IO.File]::Exists($cleanupLabPath)) {
    $ui.CleanupLab.Visibility = 'Visible'
    $ui.CleanupLab.Add_Click({
        try { & $cleanupLabPath -Owner $window -Language $script:language -DataRoot $DataRoot }
        catch {
            Write-BarqError $DataRoot 'CleanupLab' $_.Exception
            $script:status = 'Error'
            Update-Window
        }
    })
}
$ui.Open.Add_Click({
    $path = Open-Json 'Barq-Measure.json|Barq-Measure.json'
    if ($path) { Show-Visit $path -RestoreConditions }
})
$ui.Evidence.Add_Click({
    $path = Open-Json 'JSON (*.json)|*.json'
    if ($path) { $script:evidencePath = $path; Update-Window }
})
$ui.Clear.Add_Click({ $script:evidencePath = ''; Update-Window })
$ui.Folder.Add_Click({
    try {
        $activePath = Get-ActiveReportPath
        if (![IO.File]::Exists($activePath)) { throw 'Report file unavailable.' }
        $null = Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('/select,"' + $activePath + '"')
    } catch { Write-BarqError $DataRoot 'ShowReport' $_.Exception; $script:status = 'Error'; Update-Window }
})
$window.Add_Closing({ param($sender,$eventArgs) if ($script:work) { $eventArgs.Cancel = $true } })
$window.Add_Closed({ if ($script:wingetWindow) { $script:wingetWindow.Dispose() } })
function Select-BarqSection([string]$Section) {
    $script:section = $Section
    $ui.WorkspaceScroll.ScrollToTop()
    $ui.InputsScroll.ScrollToTop()
    $ui.DetailsScroll.ScrollToTop()
    $script:maintenance = $null
    $script:inspection = $null
    $script:tweakQueue.Clear()
    $script:tweakCurrent = ''
    switch ($Section) {
        'Apps' { $ui.WingetCatalog.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)); return }
        'Tweaks' { $ui.FullTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)); return }
        'Tests' { $script:maintenanceKind = ''; $script:status = if ($script:result) {'Saved'} else {'Ready'} }
        'Links' {
            $script:maintenanceKind = 'Section'
            $script:status = 'LinksReady'
            try { $script:links = Read-BarqLinks $DataRoot }
            catch {
                $script:links = $null
                $script:status = 'LinksReadError'
                Write-BarqError $DataRoot 'ReadLinks' $_.Exception
            }
            Show-BarqLinkList -1
        }
        default { $script:maintenanceKind = 'Section'; $script:status = $Section + 'Ready' }
    }
    Update-Window
}
$ui.Navigation.SelectedItem = $ui.AppsTab
$ui.Navigation.Add_SelectionChanged({
    param($sender,$eventArgs)
    if ($eventArgs.Source -eq $sender -and $sender.SelectedItem) {
        $ui.NavigationSearch.Clear()
        Select-BarqSection $sender.SelectedItem.Tag
        Start-WorkspaceTransition
    }
})
$ui.NavigationSearch.Add_TextChanged({ Update-NavigationFilter })
$ui.NavigationSearch.Add_PreviewKeyDown({
    param($sender,$eventArgs)
    if ($eventArgs.Key -eq 'Escape' -and $sender.Text) {
        $sender.Clear()
        $eventArgs.Handled = $true
    } elseif ($eventArgs.Key -eq 'Enter') {
        $first = $ui.Navigation.Items | Where-Object Visibility -eq 'Visible' | Select-Object -First 1
        if ($first) {
            $ui.Navigation.SelectedItem = $first
            $sender.Clear()
            $null = $first.Focus()
        }
        $eventArgs.Handled = $true
    }
})
$ui.CompactDetails.Add_Click({
    $ui.ResultsTitle.BringIntoView()
    $null = $ui.ResultsTitle.Focus()
})
$fields.scenario.Add_SelectionChanged({
    if ($fields.scenario.SelectedItem -and $fields.scenario.SelectedItem.Tag -ceq 'PrivateCreative') {
        $ui.TestConditions.IsExpanded = $true
    }
})
$window.Add_PreviewKeyDown({
    param($sender,$eventArgs)
    if ($eventArgs.Key -in 'F','K' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control' -and $ui.NavigationSearch.IsEnabled) {
        $search = if ($eventArgs.Key -eq 'F' -and $ui.WingetSearch.IsVisible) { $ui.WingetSearch } else { $ui.NavigationSearch }
        $null = $search.Focus()
        $search.SelectAll()
        $eventArgs.Handled = $true
    } elseif ($eventArgs.Key -eq 'Escape' -and $ui.WingetSearch.IsKeyboardFocused -and $ui.WingetSearch.Text) {
        $ui.WingetSearch.Clear()
        $eventArgs.Handled = $true
    }
})
$ui.InputsScroll.Add_SizeChanged({ Update-CatalogViewport })
$ui.AppsToolbar.Add_SizeChanged({ Update-CatalogViewport })
$ui.WingetFilters.Add_SizeChanged({ Update-CatalogViewport })
$window.Add_SizeChanged({ param($sender,$eventArgs) Update-WorkspaceLayout $eventArgs.NewSize.Width $eventArgs.NewSize.Height })
Update-WorkspaceLayout $window.Width $window.Height
Select-BarqSection 'Apps'

function Save-BarqSmokeScreenshot([string]$Name) {
    $window.UpdateLayout()
    $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new(
        [int]$window.Content.ActualWidth,[int]$window.Content.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($window.Content)
    $png = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $image = [IO.File]::Create((Join-Path $SmokeDirectory $Name))
    try { $png.Save($image) } finally { $image.Dispose() }
}

if ($SmokeDirectory) {
    $null = [IO.Directory]::CreateDirectory($SmokeDirectory)
    function Assert-SmokeTweakActions([string]$Id,$Preview,[string]$Expected) {
        $script:maintenanceKind = $Id
        $script:maintenance = $Preview
        Update-Window
        $buttons = @($ui.Findings.Children | Where-Object { $_ -is [Windows.Controls.Button] -and $_.Tag -is [hashtable] })
        if ($buttons.Count -ne 1 -or $buttons[0].Tag.handler -cne $Expected -or !$buttons[0].Content) {
            throw "Unexpected $Id action in the $($script:language) preview."
        }
    }
    $window.Show()
    try {
        if ($ui.Navigation.SelectedItem -ne $ui.AppsTab -or $ui.WingetUninstall.Visibility -ne 'Visible') {
            throw 'Apps must open with the WinGet catalog and uninstall action available.'
        }
        if (@($wingetCatalog | Where-Object { !$_.icon -or $_.icon.PixelWidth -ne 64 -or $_.icon.PixelHeight -ne 64 }).Count -or
            $ui.AppIcon.Source -ne $ui.WingetPackage.SelectedItem.icon) {
            throw 'Each catalog entry must load its packaged app icon and show it in the selection panel.'
        }
        if ($ui.QueueEmpty.Text -cne (Get-Text 'WingetQueueEmpty') -or !$ui.QueueEmpty.IsVisible -or $ui.QueueCount.Text -ne '0' -or
            $ui.WingetQueueOpen.Visibility -ne 'Visible') {
            throw 'The Apps tab must show the empty install list and the Open saved list action.'
        }
        if ($window.Tag -isnot [bool]) { throw 'Windows motion preference is unavailable.' }
        $window.Tag = $true
        Show-QueueFeedback
        $queueScale = [Windows.Media.ScaleTransform]::ScaleXProperty
        $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
        if (![Windows.DependencyPropertyHelper]::GetValueSource($ui.QueueCount.RenderTransform,$queueScale).IsAnimated) {
            throw "Install-list feedback did not animate (Windows motion $($window.Tag), install list visible $($ui.AppQueue.IsVisible))."
        }
        $ui.Navigation.SelectedItem = $ui.TweaksTab
        $ui.Navigation.SelectedItem = $ui.LinksTab
        $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
        $pageIsAnimated = [Windows.DependencyPropertyHelper]::GetValueSource($ui.WorkspaceHeading,[Windows.UIElement]::OpacityProperty).IsAnimated
        if (!$pageIsAnimated -or $ui.LinksPanel.Visibility -ne 'Visible') {
            throw "Workspace transition did not start on Links (motion $($window.Tag), animated $pageIsAnimated, panel $($ui.LinksPanel.Visibility))."
        }
        Update-StatusMark $true
        $motionDeadline = [datetime]::UtcNow.AddMilliseconds(500)
        do {
            $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
            if ($ui.BusyStatusArc.RenderTransform.Angle -ne 0) { break }
            Start-Sleep -Milliseconds 15
        } while ([datetime]::UtcNow -lt $motionDeadline)
        if ($ui.BusyStatusArc.RenderTransform.Angle -eq 0) { throw 'A live job did not start the status ring.' }
        $window.Tag = $false
        $motionDeadline = [datetime]::UtcNow.AddMilliseconds(500)
        do {
            $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
            if ($ui.BusyStatusArc.RenderTransform.Angle -eq 0) { break }
            Start-Sleep -Milliseconds 15
        } while ([datetime]::UtcNow -lt $motionDeadline)
        if ($ui.BusyStatusArc.RenderTransform.Angle -ne 0 -or $ui.BusyStatusMark.Visibility -ne 'Visible') {
            throw "Reduced motion did not restore a stationary ring (angle $($ui.BusyStatusArc.RenderTransform.Angle), visibility $($ui.BusyStatusMark.Visibility))."
        }
        $ui.Navigation.SelectedItem = $ui.AppsTab
        if ($ui.WorkspaceHeading.Opacity -ne 1) {
            throw 'Reduced motion must keep the heading fully visible.'
        }
        $ui.QueueCount.RenderTransform.BeginAnimation($queueScale,$null)
        Show-QueueFeedback
        $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
        if ([Windows.DependencyPropertyHelper]::GetValueSource($ui.QueueCount.RenderTransform,$queueScale).IsAnimated) {
            throw 'Reduced motion must keep the install count still.'
        }
        $ui.Navigation.SelectedItem = $ui.TestsTab
        $fields.scenario.SelectedIndex = 1
        if (!$ui.TestConditions.IsExpanded) { throw 'Creative must reveal its test conditions.' }
        $ui.TestConditions.ApplyTemplate() | Out-Null
        $headerButton = $ui.TestConditions.Template.FindName('HeaderSite',$ui.TestConditions)
        $headerButton.SetCurrentValue([Windows.Controls.Primitives.ToggleButton]::IsCheckedProperty,$false)
        if ($ui.TestConditions.IsExpanded) { throw 'The test conditions header did not collapse the panel.' }
        $fields.scenario.SelectedIndex = 0
        foreach ($section in $sections) {
            $ui.Navigation.SelectedItem = $ui[$section + 'Tab']
            $visible = @($sections | Where-Object { $ui[$_ + 'Panel'].Visibility -eq 'Visible' })
            if ($visible.Count -ne 1 -or $visible[0] -cne $section -or !$ui[$section + 'Tab'].Header) {
                throw "Navigation check failed for $section."
            }
        }
        $ui.Navigation.SelectedItem = $ui.LinksTab
        $ui.LinkName.Text = 'Test website'
        $ui.LinkAddress.Text = 'https://example.com/barq'
        $ui.LinkSave.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if ($script:status -ne 'LinkSaved' -or $ui.LinkList.Items.Count -ne 1 -or !$ui.LinkOpen.IsEnabled) {
            throw 'Adding a link through the editor failed.'
        }
        $ui.Navigation.SelectedItem = $ui.AppsTab
        $ui.Navigation.SelectedItem = $ui.LinksTab
        $ui.LinkList.SelectedIndex = 0
        if ($ui.LinkAddress.Text -cne 'https://example.com/barq') { throw 'The saved link did not reload.' }
        $ui.LinkName.Text = 'Updated test website'
        $ui.LinkSave.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if ((Read-BarqLinks $DataRoot).items[0].name -cne 'Updated test website') { throw 'Editing the saved link failed.' }
        Update-BarqLinkList -Remove
        if ($script:status -ne 'LinkRemoved' -or $ui.LinkList.Items.Count -or (Read-BarqLinks $DataRoot).items.Count) {
            throw 'Removing a saved link failed.'
        }
        $ui.Navigation.SelectedItem = $ui.UpdatesTab
        $ui.InspectUpdate.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $deadline = [datetime]::UtcNow.AddSeconds(15)
        while ($script:work -and [datetime]::UtcNow -lt $deadline) {
            $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
            Start-Sleep -Milliseconds 35
        }
        if ($script:status -ne 'UpdateInspectionReady' -or $ui.Findings.Children.Count -lt 3 -or $ui.Folder.Visibility -ne 'Collapsed') {
            throw 'Windows Update inspection view failed.'
        }
        if ($ui.SuccessStatusMark.Visibility -ne 'Visible' -or $ui.BusyStatusMark.Visibility -ne 'Collapsed') {
            throw 'A completed inspection must end busy feedback and show the completion mark.'
        }
        $ui.Navigation.SelectedItem = $ui.TweaksTab
        $null = $script:tweakSelection.Add('ExperimentalFixture')
        $expectedPreset = @(foreach ($id in 'GameMode','BackgroundRecording','FortniteGraphics') {
            $candidate = & (Join-Path $PSScriptRoot "$id.ps1")
            $property = if ($id -eq 'BackgroundRecording') {'canDisable'} else {'canApply'}
            if ($candidate.$property) { $id }
        })
        $ui.GamingPreset.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $marked = @($ui.Findings.Children | Where-Object { $_ -is [Windows.Controls.CheckBox] -and $_.IsChecked })
        if ($script:status -ne 'GamingPresetSelected' -or $script:maintenanceKind -ne 'FullTweak' -or
            (($marked | ForEach-Object Tag) -join ',') -cne ($expectedPreset -join ',') -or
            $script:tweakSelection.Contains('ExperimentalFixture') -or
            $ui.ReviewTweaks.IsEnabled -ne ($expectedPreset.Count -gt 0)) { throw 'Competitive did not replace the selection with eligible items.' }
        $ui.ClearTweaks.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if ($script:tweakSelection.Count -or $ui.ReviewTweaks.IsEnabled) { throw 'Clearing tweak selections failed.' }
        Open-TweakById 'WindowedGames'
        $guide = @($ui.Findings.Children | Where-Object { $_ -is [Windows.Controls.Button] })
        if ($guide.Count -ne 1 -or $guide[0].Content -cne (Get-Text 'TweakOpenSettings')) {
            throw 'The windowed games card must offer a localized Windows Settings action.'
        }
        Open-TweakById 'Scheduling'
        $experiment = @(foreach ($block in $ui.Findings.Children) {
            if ($block -is [Windows.Controls.TextBlock]) {
                foreach ($run in $block.Inlines) { if ($run -is [Windows.Documents.Run]) { $run.Text } }
            }
        })
        if ((Get-Text 'TweakPerformanceUnproven') -cnotin $experiment -or ($experiment -join ' ') -cnotlike '*42 = 0x2A*') {
            throw "Scheduling card text was unexpected: $($experiment -join ' | ')."
        }
        $ui.Navigation.SelectedItem = $ui.TestsTab
        if ($SmokeVisit -or $SmokeCleanup -or $SmokeStartupReview) {
            if (!$CleanupLabCase) { $ui.CleanupAge.SelectedIndex = 1 }
            $smokeActions = [ordered]@{CleanupPreview='CleanupReady'}
            if ($SmokeStartupReview) { $smokeActions = [ordered]@{StartupReview='StartupReady'} }
            if ($SmokeVisit) {
                $fields.durationSeconds.Text = '10'
                $smokeActions = [ordered]@{Before='Saved'; CleanupPreview='CleanupReady'; StartupReview='StartupReady'}
            }
            foreach ($button in $smokeActions.Keys) {
                $ui[$button].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                $deadline = [datetime]::UtcNow.AddSeconds(45)
                while ($script:work -and [datetime]::UtcNow -lt $deadline) {
                    $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle)
                    Start-Sleep -Milliseconds 35
                }
                if ($script:status -ne $smokeActions[$button] -or ![IO.File]::Exists((Get-ActiveReportPath))) {
                    throw "$button button check failed."
                }
                if ($button -eq 'CleanupPreview' -and !$CleanupLabCase -and
                    ($script:maintenance.minimumAgeDays -ne 30 -or $script:maintenance.sample.Count -gt 20)) {
                    throw 'Cleanup preview did not honor the selected age and sample limit.'
                }
            }
        }
        if ($SmokeVisit) {
            Show-Visit $SmokeVisit -RestoreConditions
            if (!$script:result -or $ui.ReportPath.Text -ne $SmokeVisit -or $ui.Findings.Children.Count -lt 8) {
                throw 'Visit rendering check failed.'
            }
            $savedTweak = Get-BarqProperty $script:result.visit.before.conditions 'intendedTweak'
            if (!$savedTweak) { $savedTweak = 'Unspecified' }
            if ($fields.intendedTweak.SelectedItem.Tag -cne $savedTweak) {
                throw 'Intended setting selection was not restored from the visit.'
            }
            $ui.GameMode.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'GameModeReady' -or $ui.GameModeSettings.Visibility -ne 'Visible' -or
                ($ui.GameModeApply.Visibility -eq 'Visible') -ne $script:gameMode.canApply -or
                ($ui.GameModeRestore.Visibility -eq 'Visible') -ne $script:gameMode.canRestore) {
                throw 'Standard Game Mode inspection check failed.'
            }
            $ui.BackgroundRecording.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if (($ui.DisableRecording.Visibility -eq 'Visible') -ne $script:maintenance.canDisable -or
                ($ui.RestoreRecording.Visibility -eq 'Visible') -ne $script:maintenance.canRestore) {
                throw 'Background recording controls do not reflect eligibility.'
            }
            if ($script:status -ne 'RecordingReady' -or $ui.OpenCaptures.Visibility -ne 'Visible' -or
                $ui.GameModeSettings.Visibility -ne 'Collapsed' -or $ui.Findings.Children.Count -lt 5) {
                throw 'Background recording inspection check failed.'
            }
            $ui.FortniteGraphics.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'GraphicsReady' -or $ui.OpenGraphics.Visibility -ne 'Visible' -or
                $ui.OpenCaptures.Visibility -ne 'Collapsed' -or $ui.Findings.Children.Count -lt 5) {
                throw 'Fortnite graphics inspection check failed.'
            }
            if (($ui.ApplyGraphics.Visibility -eq 'Visible') -ne $script:maintenance.canApply -or
                ($ui.RestoreGraphics.Visibility -eq 'Visible') -ne $script:maintenance.hasRecovery) {
                throw 'Fortnite graphics apply and recovery controls do not reflect eligibility.'
            }
            $ui.FullTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $checklist = @($ui.Findings.Children | Where-Object { $_ -is [Windows.Controls.CheckBox] })
            if ($checklist.Count -ne $tweakCatalog.Count -or $ui.ReviewTweaks.IsEnabled -or $ui.CopyFortnitePath.Visibility -ne 'Collapsed') {
                throw 'Full Tweak must start with an empty selection.'
            }
            foreach ($item in $checklist | Where-Object Tag -in 'XboxStartup','FortniteGraphics') { $item.IsChecked = $true }
            if (!$ui.ReviewTweaks.IsEnabled) { throw 'Full Tweak selection did not enable review.' }
            $ui.ReviewTweaks.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'XboxStartupReady' -or $ui.RefreshTweak.Visibility -ne 'Visible' -or $ui.NextTweak.Visibility -ne 'Visible') {
                throw 'Full Tweak Xbox selection check failed.'
            }
            if (($ui.DisableXboxStartup.Visibility -eq 'Visible') -ne $script:maintenance.canDisable -or
                ($ui.RestoreXboxStartup.Visibility -eq 'Visible') -ne $script:maintenance.canRestore) {
                throw 'Xbox controls did not reflect the observed eligibility.'
            }
            Save-TweakBaseline 'XboxStartup' ([pscustomobject]@{state='XboxStartupOff'; target='Microsoft.GamingApp_8wekyb3d8bbwe'; token='XboxStartupOff'})
            Save-TweakBaseline 'XboxStartup' ([pscustomobject]@{state='XboxStartupOn'; target='Microsoft.GamingApp_8wekyb3d8bbwe'; token='XboxStartupOn'})
            $ui.RefreshTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:tweakBaseline.state -ne 'XboxStartupOff') { throw 'Refreshing the Xbox preview lost the original baseline.' }
            $ui.NextTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'GraphicsReady' -or $ui.NextTweak.Visibility -ne 'Collapsed' -or
                $ui.OpenXboxStartup.Visibility -ne 'Collapsed' -or $ui.DisableXboxStartup.Visibility -ne 'Collapsed' -or
                $ui.RestoreXboxStartup.Visibility -ne 'Collapsed') {
                throw 'Full Tweak must visit only the selected options.'
            }
            $savedRecoveryRoot = $fullTweakRecoveryRoot
            $savedFollowUpDataRoot = $fullTweakFollowUpDataRoot
            try {
                $fullTweakRecoveryRoot = Join-Path $SmokeDirectory 'Recovery fixture'
                $fullTweakFollowUpDataRoot = $fullTweakRecoveryRoot
                $fake = [IO.Directory]::CreateDirectory((Join-Path $fullTweakRecoveryRoot 'XboxStartupRecovery')).FullName
                [IO.File]::WriteAllText((Join-Path $fake 'Original.bin'),'Listing test only')
                $hagsFixture = [IO.Directory]::CreateDirectory((Join-Path $fullTweakFollowUpDataRoot 'Hags')).FullName
                [IO.File]::WriteAllText((Join-Path $hagsFixture 'Baseline.json'),'{"schema":1}')
                $ui.FullTweak.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                $followUp = @($ui.TweakRecoveryItems.Children)
                if (($followUp.Tag -join ',') -cne 'XboxStartup,Hags') { throw 'Full Tweak follow-up listing failed.' }
                $followUp[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                if ($script:status -ne 'XboxStartupReady' -or $ui.NextTweak.Visibility -ne 'Collapsed') {
                    throw 'Full Tweak recovery review did not route to the individual settings page.'
                }
            } finally {
                $fullTweakRecoveryRoot = $savedRecoveryRoot
                $fullTweakFollowUpDataRoot = $savedFollowUpDataRoot
            }
            $ui.PowerPlans.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'PowerPlanReady' -or $ui.OpenPowerOptions.Visibility -ne 'Visible' -or
                ($ui.ApplyBalanced.Visibility -eq 'Visible') -ne $script:maintenance.canApply -or
                ($ui.RestorePowerPlan.Visibility -eq 'Visible') -ne $script:maintenance.canRestore) {
                throw 'Standard power plan inspection check failed.'
            }
            $ui.WindowsColors.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'ColorsReady' -or $ui.OpenWindowsColors.Visibility -ne 'Visible' -or
                $ui.ColorsSetDark.Visibility -ne 'Collapsed' -or $ui.ColorsRestore.Visibility -ne 'Collapsed') {
                throw 'Standard Windows color mode inspection check failed.'
            }
            $ui.ExplorerOptions.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'ExplorerReady' -or $ui.OpenExplorer.Visibility -ne 'Visible' -or
                $ui.ExplorerToggleExtensions.Visibility -ne 'Collapsed' -or $ui.ExplorerToggleHiddenItems.Visibility -ne 'Collapsed') {
                throw 'Standard File Explorer options inspection check failed.'
            }
            $ui.TaskbarOptions.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'TaskbarReady' -or $ui.OpenTaskbar.Visibility -ne 'Visible' -or
                $ui.OpenExplorer.Visibility -ne 'Collapsed' -or $ui.ExplorerToggleTaskbarAlignment.Visibility -ne 'Collapsed' -or
                $ui.ExplorerToggleTaskView.Visibility -ne 'Collapsed') { throw 'Standard taskbar options inspection check failed.' }
            $ui.WingetCatalog.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $ui.WingetPackage.SelectedIndex = 1
            $selected = $ui.WingetPackage.SelectedItem.id
            $displayed = $ui.AppIdentity.Text.Trim([char]0x200E)
            if ($script:status -ne 'WingetReady' -or $ui.OpenTaskbar.Visibility -ne 'Collapsed' -or
                $ui.WingetCheck.Visibility -ne 'Visible' -or $ui.WingetInstall.Visibility -ne 'Visible' -or
                $selected -cne 'Notepad++.Notepad++' -or $displayed -cne $selected -or
                $ui.AppIcon.Source -ne $ui.WingetPackage.SelectedItem.icon) {
                throw "WinGet selection check failed. Status=$script:status Selected=$selected Displayed=$displayed Check=$($ui.WingetCheck.Visibility) Install=$($ui.WingetInstall.Visibility) Taskbar=$($ui.OpenTaskbar.Visibility)"
            }
            $queueClick = [Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)
            $ui.WingetQueueToggle.RaiseEvent($queueClick)
            $ui.WingetCategory.SelectedIndex = 2
            $ui.WingetSearch.Text = 'epicgames.epicgameslauncher'
            if ($ui.WingetPackage.Items.Count -ne 1 -or $ui.WingetPackage.SelectedItem.id -cne 'EpicGames.EpicGamesLauncher') {
                throw 'WinGet category and ID filtering failed.'
            }
            $ui.WingetQueueToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($wingetQueue.Count -ne 2 -or $ui.WingetBatchInstall.Visibility -ne 'Visible' -or
                $ui.QueueCount.Text -ne '2' -or $ui.QueueItems.Items.Count -ne 2 -or $ui.QueueEmpty.IsVisible) {
                throw 'WinGet queue failed to retain selections across filters.'
            }
            $ui.WingetSearch.Text = 'notepad++'
            if ($ui.WingetPackage.Items.Count -ne 0 -or $ui.WingetInstall.IsEnabled -or $ui.WingetUninstall.IsEnabled -or
                $ui.WingetQueueToggle.IsEnabled -or $ui.WingetBatchInstall.Visibility -ne 'Visible' -or
                $ui.WingetEmpty.Visibility -ne 'Visible' -or $ui.AppSelection.Visibility -ne 'Collapsed') {
                throw 'WinGet empty filter left an action available.'
            }
            $ui.WingetCategory.SelectedIndex = 0
            $ui.WingetSearch.Clear()
            $ui.WingetPackage.SelectedIndex = 1
            $ui.WingetQueueToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($wingetQueue.Count -ne 1 -or $wingetQueue.Contains('Notepad++.Notepad++')) { throw 'WinGet queue removal failed.' }
            $ui.WingetQueueClear.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($wingetQueue.Count -or $ui.WingetBatchInstall.Visibility -ne 'Collapsed') { throw 'WinGet queue clear failed.' }
            $savedList = Join-Path $SmokeDirectory 'Setup.barq-apps.json'
            & $wingetCatalogPath -Action SaveList -BatchIds '7zip.7zip,VideoLAN.VLC' -ListPath $savedList
            $null = $wingetQueue.Add('Notepad++.Notepad++')
            Import-WingetQueue $savedList
            if ($script:status -ne 'WingetListOpened' -or $wingetQueue.Count -ne 3 -or !$wingetQueue.Contains('VideoLAN.VLC')) {
                throw 'Restoring a saved install list did not merge the apps.'
            }
            $badList = Join-Path $SmokeDirectory 'Invalid.barq-apps.json'
            [IO.File]::WriteAllText($badList,'{"kind":"BarqInstallList","schemaVersion":1,"packageIds":["Google.Chrome","Other.App"]}')
            Import-WingetQueue $badList
            if ($script:status -ne 'WingetListOpenError' -or $wingetQueue.Count -ne 3 -or $wingetQueue.Contains('Google.Chrome')) {
                throw 'An invalid list partially changed the queue.'
            }
            $ui.WingetQueueClear.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $ui.PortableTools.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $ui.PortableRun.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'PortableHelp' -or $script:maintenance.text -notmatch 'PresentMon 2\.3\.1' -or
                $ui.WingetInstall.Visibility -ne 'Collapsed') { throw 'Bundled PresentMon help check failed.' }
            $ui.PortableTool.SelectedIndex = 1
            if ($script:status -ne 'PortableReady' -or $ui.PortableRun.Visibility -ne 'Visible' -or
                $ui.PortableGuide.Visibility -ne 'Collapsed') { throw 'Local portable tool selection check failed.' }
            $ui.PortableTool.SelectedIndex = 7
            if ($ui.PortableRun.Visibility -ne 'Collapsed' -or $ui.PortableGuide.Visibility -ne 'Visible') {
                throw 'Portable tool vendor-only selection check failed.'
            }
            $ui.ObsProfiles.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $obsInput = Join-Path $SmokeDirectory 'basic.ini'
            [IO.File]::WriteAllLines($obsInput,@('[Output]','Mode=Simple','[SimpleOutput]','RecFormat2=mkv','RecQuality=Small','RecEncoder=x264'))
            Update-ObsProfile $obsInput
            if ($script:status -ne 'ObsPreviewed' -or $ui.ObsPrepare.Visibility -ne 'Visible' -or
                $ui.PortableTool.Visibility -ne 'Collapsed') { throw 'OBS recording profile preview check failed.' }
            $ui.ObsPrepare.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'ObsPrepared' -or $ui.ObsOpenFolder.Visibility -ne 'Visible' -or
                ![IO.File]::Exists((Join-Path $script:maintenance.path 'basic.ini'))) { throw 'OBS import folder UI check failed.' }
            $ui.ObsScenes.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $sceneInput = Join-Path $SmokeDirectory 'scene.json'
            [IO.File]::WriteAllText($sceneInput,'{"name":"Fixture","sources":[{"id":"scene","name":"Test Scene","settings":{"items":[]}}]}')
            Update-ObsProfile $sceneInput
            if ($script:status -ne 'ObsScenePreviewed' -or $ui.ObsPrepare.Visibility -ne 'Visible') {
                throw 'OBS scene collection preview UI check failed.'
            }
            $ui.ObsPrepare.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($script:status -ne 'ObsScenePrepared' -or $ui.ObsOpenFolder.Visibility -ne 'Visible' -or
                ![IO.File]::Exists($script:maintenance.path)) { throw 'OBS scene collection prepare UI check failed.' }
        }
        if ($SmokeCleanup -and $CleanupLabCase) {
            $ui.CleanupReviewSelection.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if (!$script:cleanupQualification -or $script:cleanupQualification.status -ne 'Verified') {
                throw 'Cleanup selection button check failed.'
            }
            $script:cleanupQualification
        }
        if ($SmokeStartupReview) {
            $protected = @($script:maintenance.sections.PSObject.Properties | ForEach-Object { $_.Value.entries } |
                Where-Object protection -CEQ 'Protected')
            if (!$protected.Count -or @($protected | Where-Object disposition -CNE 'ReportOnly').Count) {
                throw 'Expected protected startup entries to stay report-only.'
            }
            $ui.StartupReviewSelection.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if (!$script:startupQualification -or $script:startupQualification.status -cne 'Verified') {
                throw 'Startup review target verification failed.'
            }
            $script:startupQualification | Add-Member -NotePropertyName protectedEntries -NotePropertyValue 'ReportOnly' -PassThru
        }
        $ui.Navigation.SelectedItem = $ui.AppsTab
        foreach ($index in 0,1) {
            $ui.Language.SelectedIndex = $index
            $window.UpdateLayout()
            $expected = if ($index -eq 0) {'LeftToRight'} else {'RightToLeft'}
            if ($ui.Layout.FlowDirection -ne $expected -or $ui.ReportPath.FlowDirection -ne 'LeftToRight') {
                throw 'Flow direction check failed.'
            }
            $ui.NavigationSearch.Text = Get-Text 'LinksTab'
            $matchedTabs = @($ui.Navigation.Items | Where-Object Visibility -eq 'Visible')
            if ($matchedTabs.Count -ne 1 -or $matchedTabs[0] -ne $ui.LinksTab -or $ui.Navigation.SelectedItem -ne $ui.AppsTab) {
                throw "Navigation search failed in $($script:language)."
            }
            $ui.NavigationSearch.Text = '________________'
            if ($ui.NavigationEmpty.Visibility -ne 'Visible') { throw 'Navigation search did not show its empty state.' }
            $ui.NavigationSearch.Clear()
            $ui.WingetCategory.IsDropDownOpen = $true
            $popup = $ui.WingetCategory.Template.FindName('PART_Popup', $ui.WingetCategory)
            if (!$popup -or !$popup.IsOpen) { throw 'App category drop-down failed to open.' }
            $ui.WingetCategory.IsDropDownOpen = $false
            Save-BarqSmokeScreenshot "$($script:language).png"
            foreach ($section in $sections | Where-Object { $_ -ne 'Apps' }) {
                $ui.Navigation.SelectedItem = $ui[$section + 'Tab']
                Save-BarqSmokeScreenshot "$($script:language)-desktop-$section.png"
            }
            $ui.Navigation.SelectedItem = $ui.AppsTab
        }
        $window.Width = $window.MinWidth
        $window.Height = $window.MinHeight
        foreach ($index in 0,1) {
            $ui.Language.SelectedIndex = $index
            foreach ($section in $sections) {
                $tab = $ui[$section + 'Tab']
                $ui.Navigation.SelectedItem = $tab
                $window.UpdateLayout()
                $panel = $ui[$section + 'Panel']
                $bounds = $tab.TransformToAncestor($window.Content).TransformBounds([Windows.Rect]::new($tab.RenderSize))
                if ($bounds.Left -lt -1 -or $bounds.Right -gt ($window.Content.ActualWidth + 1) -or
                    $tab.Header -cne (Get-Text ($section + 'Tab')) -or !$panel.IsVisible -or $panel.ActualWidth -le 0) {
                    throw "Compact $($script:language) layout check failed for $section."
                }
                if ($ui.Navigation.TabStripPlacement -ne 'Top' -or [Windows.Controls.Grid]::GetRow($ui.DetailsPanel) -ne 2 -or
                    $ui.WorkspaceScroll.ScrollableHeight -lt 1 -or !$ui.CompactDetails.IsVisible) {
                    throw "Compact $($script:language) workspace does not scroll to details for $section."
                }
                Save-BarqSmokeScreenshot "$($script:language)-compact-$section.png"
                if ($section -eq 'Tweaks') {
                    $observed = @{state=@{display=1}; canApply=$true; canRestore=$false; token='Fixture'; reason=''; serviceSummary='Running / Automatic'}
                    Assert-SmokeTweakActions 'SysMain' $observed 'SettingApply'
                    $observed.state.display = 0
                    $observed.canApply = $false
                    $observed.canRestore = $true
                    Assert-SmokeTweakActions 'Mpo' $observed 'SettingRestore'
                    $adapter = @{adapter='Fixture Ethernet'; description='Fixture adapter'; driver='1.0'; guid=[guid]::Empty
                        token='Fixture'; current='1'; values=@(@{value='1'; label='Enabled'},@{value='0'; label='Disabled'})
                        canApply=$true; canRestore=$false; hasRecovery=$false}
                    $ethernet = @{routeKnown=$true; rows=@($adapter)}
                    Assert-SmokeTweakActions 'EthernetEee' $ethernet 'EthernetApply'
                    $adapter.canApply = $false
                    $adapter.canRestore = $true
                    $adapter.hasRecovery = $true
                    Assert-SmokeTweakActions 'EthernetEee' $ethernet 'EthernetRestore'
                    $adapter.canRestore = $false
                    $adapter.hasRecovery = $false
                    $ethernet.routeKnown = $false
                    Assert-SmokeTweakActions 'EthernetEee' $ethernet 'StageHandoff'
                }
            }
        }
        if ((Read-BarqLanguage $DataRoot) -ne 'ar') { throw 'Language preference did not persist.' }
    } finally {
        if ($script:work) { $timer.Stop(); $script:work.Dispose(); $script:work = $null }
        $window.Close()
    }
    return
}
$null = $window.ShowDialog()

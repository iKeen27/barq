#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$DataRoot, [string]$SmokeDirectory, [string]$SmokeVisit, [switch]$SmokeCleanup, [switch]$SmokeStartupReview,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$CleanupLabCase,
    [ValidatePattern('^[A-Za-z][A-Za-z0-9]{0,31}$')][string]$InitialTweak
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Report.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.HagsTracking.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Links.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.WinGetRuns.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.VisitReceipt.psm1')
if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$reader = [Xml.XmlReader]::Create((Join-Path $PSScriptRoot 'ui\Measure.xaml'))
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
$window.SetResourceReference([Windows.FrameworkElement]::TagProperty,[Windows.SystemParameters]::ClientAreaAnimationKey)
$ui = @{}
foreach ($name in 'Layout','Language','TitleText','Lead','Status','ToastCard','ToastIcon','ToastMessage','ToastDismiss','Inputs','ConditionsTitle','Hint','Before','After','Compare','Inspect',
    'ConditionFields','Numbers','Confirmations','Evidence','Clear','EvidenceName','ResultsTitle','Open','Folder','ReportPath','Findings',
    'CleanupPreview','CleanupHelperOpen','CleanupHelperExport','WindowsStorage','ShaderCache','WindowsIntegrity','StartupReview','StartupLab','CleanupLab','CleanupReviewSelection','StartupReviewSelection',
    'GameMode','GameModeSettings','GameModeApply','GameModeRestore','BackgroundRecording','OpenCaptures','DisableRecording','RestoreRecording','FortniteGraphics','OpenGraphics',
    'PowerPlans','OpenPowerOptions','ApplyBalanced','RestorePowerPlan','Hags','OpenHagsSettings','SaveHagsBaseline','PrepareHagsTest','RefreshHags',
    'WindowsColors','OpenWindowsColors','ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark','ColorsRestore',
    'ExplorerOptions','OpenExplorer','ExplorerToggleExtensions','ExplorerToggleHiddenItems','ExplorerRestoreExtensions','ExplorerRestoreHiddenItems',
    'TaskbarOptions','OpenTaskbar','ExplorerToggleTaskbarAlignment','ExplorerToggleTaskView','ExplorerRestoreTaskbarAlignment','ExplorerRestoreTaskView',
    'WingetCatalog','WingetPackage','WingetCheck','WingetInstall','WingetUninstall','PortableTools','PortableTool','PortablePage','PortableRun','PortableGuide',
    'WingetFilters','WingetSearch','WingetSearchLabel','WingetCategory','WingetQueueToggle','WingetQueueClear','WingetBatchInstall','WingetRetry',
    'WingetQueueOpen','WingetQueueSave','WingetReadinessPanel','WingetClientState','WingetSourceGuidance','WingetReadinessCheck','WingetInstallerHelp','WingetCopyId',
    'GamingToolGrid','XboxToolGrid','WindowsToolGrid',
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
    'FullTweak','ExportVisitReceipt','XboxStartup','XboxServices','OpenXboxStartup','DisableXboxStartup','RestoreXboxStartup','CopyFortnitePath','ApplyGraphics','RestoreGraphics','RefreshTweak','ReviewTweaks','NextTweak',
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
$script:wingetRun = $null
$script:wingetRunStatus = ''
$script:wingetRunStamp = ''
$script:wingetReadiness = [pscustomobject]@{client='WingetClientNotChecked'; source='WingetSourceNotChecked'}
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
$script:visitVerifiedTweaks = @{}
$script:visitWinGetAttempts = [Collections.Generic.List[object]]::new()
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

$toastTimer = [Windows.Threading.DispatcherTimer]::new()
$toastVisuals = @{
    Info = @{ brush='MutedBrush'; icon='M 8,1 A 7,7 0 1 1 7.99,1 Z M 8,5 L 8,5.1 M 8,8 L 8,11'; seconds=5 }
    Success = @{ brush='AccentBrush'; icon='M 8,1 A 7,7 0 1 1 7.99,1 Z M 4.5,8 L 7,10.5 L 11.5,5.5'; seconds=4 }
    Warning = @{ brush='WarningBrush'; icon='M 8,1 L 15,14 L 1,14 Z M 8,6 L 8,9 M 8,11.5 L 8,11.6'; seconds=8 }
    Error = @{ brush='FailureBrush'; icon='M 8,1 A 7,7 0 1 1 7.99,1 Z M 8,4.5 L 8,8.5 M 8,11 L 8,11.1'; seconds=8 }
}
$script:lastToastStatus = ''
$script:toastReturnFocus = $null

function Hide-BarqToast {
    $toastTimer.Stop()
    $restoreFocus = $ui.ToastCard.IsKeyboardFocusWithin
    $ui.ToastCard.Visibility = 'Collapsed'
    if ($restoreFocus -and $script:toastReturnFocus -is [Windows.UIElement] -and
        $script:toastReturnFocus.IsVisible -and $script:toastReturnFocus.IsEnabled) {
        $null = $script:toastReturnFocus.Focus()
    }
    $script:toastReturnFocus = $null
}

function Show-BarqToast([string]$Tone,[string]$Message) {
    if (!$window.IsVisible) { return }
    if (!$ui.ToastCard.IsKeyboardFocusWithin) {
        $script:toastReturnFocus = [Windows.Input.Keyboard]::FocusedElement
    }
    $visual = $toastVisuals[$Tone]
    $ui.ToastIcon.Stroke = $window.FindResource($visual.brush)
    $ui.ToastIcon.Data = [Windows.Media.Geometry]::Parse($visual.icon)
    $ui.ToastMessage.Text = $Message
    $ui.ToastCard.Visibility = 'Visible'
    if ([Windows.Automation.Peers.AutomationPeer]::ListenerExists([Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged)) {
        $peer = [Windows.Automation.Peers.FrameworkElementAutomationPeer]::CreatePeerForElement($ui.ToastMessage)
        if ($peer) { $peer.RaiseAutomationEvent([Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
    }
    $toastTimer.Stop()
    $toastTimer.Interval = [TimeSpan]::FromSeconds($visual.seconds)
    if (!$ui.ToastCard.IsMouseOver -and !$ui.ToastCard.IsKeyboardFocusWithin) { $toastTimer.Start() }
}

function Update-BarqStatusToast {
    if ($script:lastToastStatus -eq $script:status) { return }
    $script:lastToastStatus = $script:status
    $tone = switch -Regex ($script:status) {
        '^(WingetIdCopyFailed|Error|.+Error)$' { 'Error'; break }
        '^(LinkInvalid|TweakExternalChange|TweakDenied|TweakNoRecovery)$' { 'Warning'; break }
        '^(LinkSaved|LinkRemoved|WingetListOpened|WingetListSaved|VisitReceiptSaved|HagsBaselineSaved|ObsPrepared|ObsScenePrepared|TweakStored|TweakRestored|(?:GameMode|Graphics|PowerPlan|Colors|Explorer)(?:Applied|Restored)|RecordingRestored)$' { 'Success'; break }
    }
    if ($tone) { Show-BarqToast $tone (Get-Text $script:status) }
}

$ui.ToastDismiss.Add_Click({ Hide-BarqToast })
$toastTimer.Add_Tick({ Hide-BarqToast })
$ui.ToastCard.Add_MouseEnter({ $toastTimer.Stop() })
$ui.ToastCard.Add_MouseLeave({ if (!$ui.ToastCard.IsKeyboardFocusWithin -and $ui.ToastCard.IsVisible) { $toastTimer.Start() } })
$ui.ToastCard.Add_IsKeyboardFocusWithinChanged({
    if ($ui.ToastCard.IsKeyboardFocusWithin) { $toastTimer.Stop() }
    elseif (!$ui.ToastCard.IsMouseOver -and $ui.ToastCard.IsVisible) { $toastTimer.Start() }
})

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
    $ui.ToastCard.VerticalAlignment = if ($compact) {'Top'} else {'Bottom'}
    $ui.ToastCard.Margin = if ($compact) {'18,61,18,0'} else {'18,0,18,47'}
    $ui.ToastCard.Width = if ($compact) {390} else {342}
    $ui.ToastCard.Padding = if ($compact) {'10,4'} else {'12,10'}
    foreach ($grid in $ui.GamingToolGrid,$ui.XboxToolGrid,$ui.WindowsToolGrid) {
        $grid.Columns = if ($compact) {1} else {2}
    }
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
        elseif ($script:status -in 'Saved','Observed','CleanupReady','StartupReady','HagsReady','UpdateInspectionReady','LinkSaved','VisitReceiptSaved','WingetIdCopied') { 'Success' }
        elseif ($script:status -in 'Error','VisitReceiptError','WingetIdCopyFailed') { 'Error' }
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

function Add-Finding([string]$Label, [string]$Value, [switch]$Technical, [switch]$Heading, [switch]$LabelLeftToRight,
    [ValidateSet('Warning','Failure')][string]$Tone) {
    $line = [Windows.Controls.TextBlock]::new()
    $line.TextWrapping = 'Wrap'
    $line.Margin = '0,3,0,3'
    if ($Heading) { $line.FontSize = 16; $line.FontWeight = 'SemiBold'; $line.Margin = '0,9,0,4' }
    if ($Tone) { $line.Foreground = $window.FindResource($Tone + 'Brush') }
    if ($Label) {
        $labelRun = [Windows.Documents.Run]::new($Label)
        if ($LabelLeftToRight) { $labelRun.FlowDirection = 'LeftToRight' }
        $null = $line.Inlines.Add($labelRun)
    }
    if ($Value) {
        if ($Label) { $null = $line.Inlines.Add([Windows.Documents.Run]::new('  ')) }
        $run = [Windows.Documents.Run]::new($Value)
        if ($Label -and !$Heading -and !$Tone) { $run.Foreground = $window.FindResource('MutedBrush') }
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
        if ($snapshot.restartStatus -eq 'Observed' -and $snapshot.restartRequired) {
            Add-Finding (Get-Text 'UpdateRestart') (Get-Text $restartKey) -Heading -Tone Warning
        } else { Add-Finding (Get-Text 'UpdateRestart') (Get-Text $restartKey) -Heading }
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
                $result = "{0} · {1}" -f (Get-Text $operationKey),(Get-Text $resultKey)
                $date = $entry.dateUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm')
                if ($entry.result -eq 4) { Add-Finding $result $date -Technical -Tone Failure }
                elseif ($entry.result -eq 3) { Add-Finding $result $date -Technical -Tone Warning }
                else { Add-Finding $result $date -Technical }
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
    if ($script:maintenanceKind -eq 'XboxServices') {
        Add-Finding (Get-Text 'XboxSvcReadOnly') ''
        foreach ($row in $script:maintenance.services) {
            Add-Finding '' $row.name -Heading -Technical
            Add-Finding (Get-Text $row.feature) ''
            if ($row.presence -eq 'Missing') { Add-Finding (Get-Text 'XboxSvcMissing') ''; continue }
            if ($row.presence -eq 'Unknown') { Add-Finding (Get-Text 'XboxSvcPresenceUnknown') '' }
            Add-Finding (Get-Text 'XboxSvcRuntime') (Get-Text "XboxSvcState$($row.runtime)")
            Add-Finding (Get-Text 'XboxSvcStartup') (Get-Text "XboxSvcMode$($row.startMode)")
            Add-Finding (Get-Text 'XboxSvcDelayed') (Get-Text "XboxSvcValue$($row.delayed)")
            $triggerText = if ($null -eq $row.startTriggers -or $null -eq $row.stopTriggers) {
                Get-Text 'XboxSvcValueUnknown'
            } else { (Get-Text 'XboxSvcTriggerCounts') -f $row.startTriggers,$row.stopTriggers }
            Add-Finding (Get-Text 'XboxSvcTriggers') $triggerText
            foreach ($field in 'requires','dependents') {
                $list = $row.$field
                $description = if ($null -eq $list) { Get-Text 'XboxSvcValueUnknown' }
                    elseif (!$list.Count) { Get-Text 'XboxSvcValueNone' }
                    else { $list -join ', ' }
                Add-Finding (Get-Text "XboxSvc$field") $description -Technical:($null -ne $list -and $list.Count -gt 0)
            }
            $policy = if ($row.groupPolicy -eq 'Observed') { Get-Text "XboxSvcMode$($row.policyMode)" }
                else { Get-Text "XboxSvcPolicy$($row.groupPolicy)" }
            Add-Finding (Get-Text 'XboxSvcGroupPolicy') $policy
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
        if ($null -ne $script:maintenance.requiredBytes) {
            Add-Finding (Get-Text 'ObsSceneRequiredBytes') ('{0:N0}' -f $script:maintenance.requiredBytes) -Technical
            if ($null -ne $script:maintenance.availableBytes) {
                Add-Finding (Get-Text 'ObsSceneAvailableBytes') ('{0:N0}' -f $script:maintenance.availableBytes) -Technical
            }
        }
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
        if ($script:wingetRunStatus) {
            $summary = Get-Text $script:wingetRunStatus
            if ($script:wingetRun) { $summary = '{0} / {1}' -f (Get-Text "WingetRunAction$($script:wingetRun.action)"),$summary }
            Add-Finding (Get-Text 'WingetRunHeading') $summary -Heading
            if ($script:wingetRun) {
                foreach ($row in $script:wingetRun.rows) {
                    $app = $wingetCatalog | Where-Object id -CEQ $row.id
                    $outcome = if ($script:wingetRunStatus -ne 'WingetRunRunning' -and $row.outcome -in 'Pending','Working') {
                        'Incomplete'
                    } else { $row.outcome }
                    $detail = '{0} / {1}' -f (Get-Text ("WingetOutcome$outcome")),(Get-Text ("WingetInstalled$($row.installed)"))
                    if ($outcome -eq 'Failed') { Add-Finding $app.name $detail -LabelLeftToRight -Tone Failure }
                    elseif ($outcome -in 'Unknown','Incomplete','RestartRequired') { Add-Finding $app.name $detail -LabelLeftToRight -Tone Warning }
                    else { Add-Finding $app.name $detail -LabelLeftToRight }
                }
            }
        }
        elseif ($ui.WingetPackage.SelectedItem) { Add-Finding (Get-Text 'WingetInfo') '' }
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
            Add-Finding (Get-Text 'CleanupCandidates') "$($script:maintenance.count) | $size B" -Heading -Technical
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
    if ($script:maintenanceKind -in 'ObsProfiles','ObsScenes','FullTweak','XboxStartup','XboxServices','Section','InspectUpdate') { return '' }
    if ($script:maintenanceKind -in 'GameMode','BackgroundRecording','FortniteGraphics','PowerPlans','Hags','WindowsColors','ExplorerOptions','TaskbarOptions','WingetCatalog','PortableTools') { return '' }
    if ($script:maintenanceKind -eq 'CleanupPreview') { return $script:maintenance.planPath }
    if ($script:maintenanceKind -eq 'StartupReview') { return $script:maintenance.reportPath }
    if ($script:result) { return $script:result.path }
    return ''
}

function Update-Window {
    $ui.Layout.FlowDirection = if ($script:language -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
    $ui.ToastCard.HorizontalAlignment = if ($script:language -eq 'ar') {'Left'} else {'Right'}
    $dismissLabel = Get-Text 'ToastDismiss'
    $ui.ToastDismiss.ToolTip = $dismissLabel
    [Windows.Automation.AutomationProperties]::SetName($ui.ToastDismiss,$dismissLabel)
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
    foreach ($key in 'Before','After','Compare','Inspect','Evidence','Clear','Open','Folder','CleanupPreview','CleanupHelperOpen','CleanupHelperExport','WindowsStorage','ShaderCache','WindowsIntegrity','StartupReview','StartupLab','CleanupLab',
        'GameMode','GameModeSettings','GameModeApply','GameModeRestore','BackgroundRecording','OpenCaptures','DisableRecording','RestoreRecording','FortniteGraphics','OpenGraphics',
        'PowerPlans','OpenPowerOptions','ApplyBalanced','RestorePowerPlan','Hags','OpenHagsSettings','SaveHagsBaseline','RefreshHags',
        'WindowsColors','OpenWindowsColors','ColorsSetLight','ColorsSetDark','ColorsSetWindowsDark','ColorsSetAppsDark','ColorsRestore',
        'ExplorerOptions','OpenExplorer','ExplorerRestoreExtensions','ExplorerRestoreHiddenItems',
        'TaskbarOptions','OpenTaskbar','ExplorerRestoreTaskbarAlignment','ExplorerRestoreTaskView','WingetCatalog','WingetCheck','WingetInstall',
        'PortableTools','PortablePage','ObsProfiles','ObsScenes','ObsOpenFolder','WingetUninstall',
        'InstalledApps','StorageSense','RepairWindows','ScanWindowsImage','OpenWindowsUpdate','InspectUpdate','OpenUpdateHistory','OpenUpdateAdvanced',
        'WingetQueueClear','WingetBatchInstall','WingetRetry','WingetQueueOpen','WingetQueueSave','WingetReadinessCheck','WingetInstallerHelp','WingetCopyId',
        'GamingPreset','ClearTweaks','LinkSave','LinkNew','LinkOpen','LinkRemove',
        'FullTweak','ExportVisitReceipt','XboxStartup','XboxServices','OpenXboxStartup','DisableXboxStartup','RestoreXboxStartup','CopyFortnitePath','ApplyGraphics','RestoreGraphics','RefreshTweak','ReviewTweaks','NextTweak','CompactDetails') {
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
    foreach ($name in 'CleanupAge','CleanupHelperOpen','CleanupHelperExport','StorageSense','ScanWindowsImage','RepairWindows','OpenWindowsUpdate','InspectUpdate','OpenUpdateHistory','OpenUpdateAdvanced') { $ui[$name].IsEnabled = !$busy }
    $ui.CleanupAge.IsEnabled = $ui.CleanupAge.IsEnabled -and !$CleanupLabCase
    $showTweak = !$busy -and $script:maintenanceKind -eq 'FullTweak'
    $showGraphics = !$busy -and $script:maintenanceKind -eq 'FortniteGraphics'
    $showXbox = !$busy -and $script:maintenanceKind -eq 'XboxStartup'
    $ui.FullTweak.IsEnabled = !$busy
    $ui.ExportVisitReceipt.IsEnabled = !$busy
    $ui.GamingPreset.IsEnabled = !$busy
    $ui.XboxStartup.IsEnabled = !$busy
    $ui.XboxServices.IsEnabled = !$busy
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
    $checkingWinget = $busy -and $script:workAction -eq 'WingetReadiness'
    $showWinget = (!$busy -or $checkingWinget) -and $script:maintenanceKind -eq 'WingetCatalog'
    $ui.ResultsTitle.Visibility = if ($showWinget) {'Collapsed'} else {'Visible'}
    foreach ($name in 'WingetReadinessPanel','WingetFilters','WingetCheck','WingetInstall','WingetUninstall','WingetQueueToggle','WingetQueueOpen','AppQueue') {
        $ui[$name].Visibility = if ($showWinget) {'Visible'} else {'Collapsed'}
    }
    foreach ($name in 'WingetCheck','WingetInstall','WingetUninstall') {
        $ui[$name].IsEnabled = $showWinget -and !$busy -and $null -ne $ui.WingetPackage.SelectedItem
    }
    $ui.WingetQueueToggle.IsEnabled = $showWinget -and $null -ne $ui.WingetPackage.SelectedItem
    $ui.WingetBatchInstall.IsEnabled = $showWinget -and !$busy
    $canRetry = $showWinget -and !$busy -and $script:wingetRun -and $script:wingetRunStatus -ne 'WingetRunRunning' -and
        @(Get-BarqWinGetRetryRows $script:wingetRun).Count -gt 0
    $ui.WingetRetry.Visibility = if ($canRetry) {'Visible'} else {'Collapsed'}
    $ui.WingetReadinessCheck.IsEnabled = $showWinget -and !$busy
    if ($showWinget) { $ui.CompactDetails.Content = Get-Text 'QueueHeading' }
    $clientState = $script:wingetReadiness.client
    $sourceState = $script:wingetReadiness.source
    $clientIssue = !$checkingWinget -and $clientState -notin 'WingetClientNotChecked','WingetClientResponded'
    $sourceIssue = !$checkingWinget -and $clientState -eq 'WingetClientResponded' -and $sourceState -notin 'WingetSourceNotChecked','WingetSourceResponded'
    $readinessText = if ($checkingWinget) { 'WingetReadinessRunning' }
        elseif ($sourceIssue) { $sourceState }
        elseif ($clientState -eq 'WingetClientResponded' -and $sourceState -eq 'WingetSourceResponded') { 'WingetReadinessResponded' }
        else { $clientState }
    $ui.WingetClientState.Text = Get-Text $readinessText
    $ui.WingetClientState.Tag = if ($clientIssue -or $sourceIssue) {'Attention'} else {$null}
    $ui.WingetClientState.ToolTip = if ($readinessText -eq 'WingetReadinessResponded') { Get-Text 'WingetSourceResponded' } else { $null }
    $ui.WingetSourceGuidance.Text = if ($sourceIssue) { Get-Text ("${sourceState}Guidance") } else { '' }
    $ui.WingetSourceGuidance.Visibility = if ($sourceIssue) {'Visible'} else {'Collapsed'}
    $ui.WingetInstallerHelp.Visibility = if ($showWinget -and $clientIssue) {'Visible'} else {'Collapsed'}
    $package = $ui.WingetPackage.SelectedItem
    $ui.AppSelection.Visibility = if ($showWinget -and $package) {'Visible'} else {'Collapsed'}
    $ui.AppIcon.Source = if ($package) { $package.icon } else { $null }
    $ui.AppName.Text = if ($package) {[char]0x200E + $package.name + [char]0x200E} else {''}
    $ui.AppIdentity.Text = if ($package) {[char]0x200E + $package.id + [char]0x200E} else {''}
    $ui.WingetCopyId.IsEnabled = $showWinget -and $null -ne $package
    [Windows.Automation.AutomationProperties]::SetName($ui.WingetCopyId, (Get-Text 'WingetCopyIdLabel'))
    $ui.WingetCatalog.Tag = if ($showWinget) {'Active'} else {$null}
    $ui.WingetPackage.Visibility = if ($showWinget -and $ui.WingetPackage.Items.Count) {'Visible'} else {'Collapsed'}
    $ui.WingetMatchCount.Text = (Get-Text 'WingetMatchCount') -f $ui.WingetPackage.Items.Count
    $ui.WingetEmpty.Text = Get-Text 'WingetNoMatch'
    $ui.WingetEmpty.Visibility = if ($showWinget -and !$ui.WingetPackage.Items.Count) {'Visible'} else {'Collapsed'}
    $packageQueued = $package -and $wingetQueue.Contains($package.id)
    $ui.WingetQueueToggle.Content = Get-Text $(if ($packageQueued) {'WingetQueueRemove'} else {'WingetQueueAdd'})
    $ui.WingetQueueToggle.Tag = if ($packageQueued) {'Queued'} else {$null}
    $ui.WingetInstall.Tag = if (!$wingetQueue.Count) {'Primary'} else {$null}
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
    $ui.Before.Tag = if (!$ui.After.IsEnabled) {'Primary'} else {$null}
    $ui.After.Tag = if ($ui.After.IsEnabled) {'Primary'} else {$null}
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
    Update-BarqStatusToast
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
        if ($script:workAction -eq 'WingetReadiness') {
            $script:wingetReadiness = $value
            $script:status = 'WingetReadinessChecked'
            return
        }
        $script:maintenance = $null
        $script:maintenanceKind = ''
        $script:startupReviewTarget = $null
        if ($script:workAction -in 'CleanupPreview','StartupReview','Hags','InspectUpdate','XboxServices') {
            $script:maintenance = $value
            $script:maintenanceKind = $script:workAction
            $script:status = switch ($script:workAction) {
                'CleanupPreview' { 'CleanupReady' }
                'StartupReview' { 'StartupReady' }
                'Hags' { 'HagsReady' }
                'InspectUpdate' { 'UpdateInspectionReady' }
                'XboxServices' { 'XboxServicesReady' }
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
        if ($script:workAction -eq 'WingetReadiness') {
            $script:wingetReadiness = [pscustomobject]@{client='WingetClientUnknown'; source='WingetSourceNotChecked'}
        }
        $script:status = 'Error'
    } finally {
        $script:work.Dispose()
        $script:work = $null
        $script:async = $null
        Update-Window
        if ($script:status -eq 'Saved') {
            Show-BarqToast 'Success' (Get-Text 'Saved')
        } elseif ($script:status -eq 'WingetReadinessChecked') {
            $tone = if ($ui.WingetClientState.Tag -eq 'Attention') {'Warning'} else {'Success'}
            Show-BarqToast $tone $ui.WingetClientState.Text
        }
    }
})

function Start-Work([string]$Action) {
    if ($script:work) { return }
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
        } elseif ($Action -eq 'XboxServices') {
            $null = $script:work.AddCommand((Join-Path $PSScriptRoot 'XboxServices.ps1'))
        } elseif ($Action -eq 'WingetReadiness') {
            $null = $script:work.AddCommand($wingetCatalogPath).AddParameter('Action','Readiness')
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
    Hide-BarqToast
    $script:language = $ui.Language.SelectedItem.Tag
    try { Write-BarqLanguage $DataRoot $script:language }
    catch { $script:status = 'PreferenceError'; Write-BarqError $DataRoot 'Language' $_.Exception }
    Update-Window
})
$ui.Before.Add_Click({ Start-Work 'Before' })
$ui.After.Add_Click({ Start-Work 'After' })
$ui.Inspect.Add_Click({ Start-Work 'Inspect' })
$ui.CleanupPreview.Add_Click({ Start-Work 'CleanupPreview' })
$ui.CleanupHelperOpen.Add_Click({
    if ($script:work) { return }
    try {
        $helper = Join-Path $PSScriptRoot 'cleanup-preview\Start-CleanupPreview.ps1'
        $shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        # The operator clicked to open a separate interactive window.
        $launch = [Diagnostics.ProcessStartInfo]::new($shell)
        $launch.Arguments = '-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "{0}" -Language {1}' -f $helper,$script:language
        $launch.UseShellExecute = $true
        $process = [Diagnostics.Process]::Start($launch)
        if ($process) { $process.Dispose() }
        $script:status = 'CleanupHelperOpened'
    } catch {
        $script:status = 'CleanupHelperOpenError'
        Write-BarqError $DataRoot 'OpenCleanupHelper' $_.Exception
    }
    Update-Window
})
$ui.CleanupHelperExport.Add_Click({
    if ($script:work) { return }
    $dialog = [Microsoft.Win32.SaveFileDialog]::new()
    $dialog.Title = Get-Text 'CleanupHelperExport'
    $dialog.Filter = 'ZIP (*.zip)|*.zip'
    $dialog.DefaultExt = '.zip'
    $dialog.FileName = 'Barq-CleanupPreview.zip'
    $dialog.OverwritePrompt = $false
    if (!$dialog.ShowDialog($window)) { return }
    try {
        $result = & (Join-Path $PSScriptRoot 'Export-CleanupPreview.ps1') -Path $dialog.FileName
        $script:status = $result.status
    } catch {
        $script:status = 'CleanupHelperExportError'
        Write-BarqError $DataRoot 'ExportCleanupPreview' $_.Exception
    }
    Update-Window
})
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
$ui.XboxServices.Add_Click({ Start-Work 'XboxServices' })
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
    $null = Update-WingetRun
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
function Update-WingetRun {
    $file = Get-BarqLatestWinGetRun $DataRoot
    $stamp = if ($file) { "$($file.FullName)|$($file.LastWriteTimeUtc.Ticks)|$($file.Length)" } else { '' }
    $changed = $stamp -cne $script:wingetRunStamp
    if ($changed) {
        $script:wingetRunStamp = $stamp
        $script:wingetRun = $null
        if ($file) {
            try { $script:wingetRun = Read-BarqWinGetRun $file.FullName $wingetCatalog.id }
            catch { Write-BarqError $DataRoot 'WingetRun' $_.Exception }
        }
    }
    $status = if ($script:wingetRun) {
        switch ($script:wingetRun.status) {
            'Queued' { if (([DateTime]::UtcNow - $file.LastWriteTimeUtc).TotalSeconds -lt 10) {'WingetRunRunning'} else {'WingetRunIncomplete'} }
            'Running' { if (Test-BarqWinGetRunActive $script:wingetRun) {'WingetRunRunning'} else {'WingetRunIncomplete'} }
            'Completed' { if (@($script:wingetRun.rows | Where-Object outcome -In 'Pending','Working').Count) {'WingetRunIncomplete'} else {'WingetRunCompleted'} }
            'Cancelled' { 'WingetRunCancelled' }
            'Blocked' { 'WingetRunBlocked' }
        }
    } elseif ($file) { 'WingetRunUnreadable' } else { '' }
    if ($status -cne $script:wingetRunStatus) { $changed = $true; $script:wingetRunStatus = $status }
    return $changed
}
$wingetRunTimer = [Windows.Threading.DispatcherTimer]::new()
$wingetRunTimer.Interval = [TimeSpan]::FromSeconds(1)
$wingetRunTimer.Add_Tick({
    if ($script:maintenanceKind -ne 'WingetCatalog') { return }
    $previous = $script:wingetRunStatus
    if (Update-WingetRun) { Update-Window }
    if ($previous -ne 'WingetRunRunning' -or !$script:wingetRunStatus -or $script:wingetRunStatus -eq $previous) { return }
    $tone = switch ($script:wingetRunStatus) {
        'WingetRunBlocked' {'Error'}
        'WingetRunUnreadable' {'Error'}
        'WingetRunIncomplete' {'Warning'}
        default {'Info'}
    }
    Show-BarqToast $tone (Get-Text $script:wingetRunStatus)
})
$wingetRunTimer.Start()

function Open-BarqWinget([string]$Action,[switch]$Retry) {
    if ($script:work -and $script:workAction -eq 'WingetReadiness') { return }
    $null = Update-WingetRun
    if (($script:wingetWindow -and !$script:wingetWindow.HasExited) -or $script:wingetRunStatus -eq 'WingetRunRunning') {
        $script:status = 'WingetWindowActive'
        Update-Window
        return
    }
    $previous = $null
    if ($Retry) {
        $previous = $script:wingetRun
        if (!$previous) { return }
        $packages = @(Get-BarqWinGetRetryRows $previous)
        if (!$packages.Count) { return }
        $Action = $previous.action
        $names = @($wingetCatalog | Where-Object { $_.id -cin $packages.id } | ForEach-Object name)
        if (!(Confirm-BarqAction 'WingetRetry' 'WingetRetryConfirm' (Get-Text "WingetRunAction$Action") ($names -join "`n"))) { return }
        $selection = if ($Action -eq 'InstallBatch') { '-BatchIds "{0}"' -f ($packages.id -join ',') } else { '-Id "{0}"' -f $packages[0].id }
    } elseif ($Action -eq 'InstallBatch') {
        $packages = @($wingetCatalog | Where-Object { $wingetQueue.Contains($_.id) })
        if (!$packages.Count) { return }
        $confirmed = Confirm-BarqAction 'WingetBatchInstall' 'WingetBatchQuestion' '' ($packages.name -join "`n")
        if (!$confirmed) { return }
        $selection = '-BatchIds "{0}"' -f ($packages.id -join ',')
    } else {
        $package = $ui.WingetPackage.SelectedItem
        if (!$package) { return }
        if ($Action -in 'Install','Uninstall' -and !(Confirm-BarqAction ('Winget' + $Action) ('Winget' + $Action + 'Question') $package.name)) { return }
        $packages = @($package)
        $selection = '-Id "{0}"' -f $package.id
    }
    $receiptPath = $null
    $targets = @($packages.id)
    try {
        $receiptPath = New-BarqWinGetRun $DataRoot $Action $targets $previous
        $script:visitWinGetAttempts.Add(@{path=$receiptPath; action=$Action; targets=$targets})
        $system = [Environment]::SystemDirectory
        $shell = Join-Path $system 'WindowsPowerShell\v1.0\powershell.exe'
        $launch = [Diagnostics.ProcessStartInfo]::new($shell)
        $launch.Arguments = '-NoProfile -NoExit -ExecutionPolicy Bypass -File "{0}" -Action {1} {2} -ReceiptPath "{3}"' -f
            $wingetCatalogPath,$Action,$selection,$receiptPath
        $launch.WorkingDirectory = $system
        $launch.UseShellExecute = $true
        if ($script:wingetWindow) { $script:wingetWindow.Dispose() }
        $script:wingetWindow = [Diagnostics.Process]::Start($launch)
        $script:status = 'WingetOpened'
    } catch {
        if (!$receiptPath) { $script:visitWinGetAttempts.Add(@{path=''; action=$Action; targets=$targets}) }
        $script:status = 'WingetError'
        Write-BarqError $DataRoot 'WingetCatalog' $_.Exception
        if ($receiptPath) {
            try {
                $run = Read-BarqWinGetRun $receiptPath $wingetCatalog.id
                if ($run.status -eq 'Queued') { $run.status = 'Blocked'; Save-BarqWinGetRun $receiptPath $run }
            } catch { Write-BarqError $DataRoot 'WingetRun' $_.Exception }
        }
    }
    $null = Update-WingetRun
    Update-Window
}
$ui.WingetCheck.Add_Click({ Open-BarqWinget 'Check' })
function Set-BarqClipboardText([string]$Text) {
    [Windows.Clipboard]::SetText($Text)
}
$ui.WingetCopyId.Add_Click({
    $package = $ui.WingetPackage.SelectedItem
    if (!$ui.WingetCopyId.IsEnabled -or !$package) { return }
    try {
        Set-BarqClipboardText $package.id
        $script:status = 'WingetIdCopied'
    } catch {
        $script:status = 'WingetIdCopyFailed'
        Write-BarqError $DataRoot 'CopyWingetId' $_.Exception
    }
    Update-Window
    if ($script:status -eq 'WingetIdCopied') { Show-BarqToast 'Success' (Get-Text 'WingetIdCopied') }
})
$ui.WingetReadinessCheck.Add_Click({ Start-Work 'WingetReadiness' })
$ui.WingetInstallerHelp.Add_Click({
    try { $null = Start-Process -FilePath 'https://learn.microsoft.com/en-us/windows/msix/app-installer/install-update-app-installer' }
    catch {
        $script:status = 'WingetError'
        Write-BarqError $DataRoot 'WingetInstallerHelp' $_.Exception
        Update-Window
    }
})
$ui.WingetInstall.Add_Click({ Open-BarqWinget 'Install' })
$ui.WingetUninstall.Add_Click({ Open-BarqWinget 'Uninstall' })
$ui.WingetQueueToggle.Add_Click({
    $package = $ui.WingetPackage.SelectedItem
    if (!$package) { return }
    $added = $wingetQueue.Add($package.id)
    if (!$added) { $null = $wingetQueue.Remove($package.id) }
    Update-Window
    Show-QueueFeedback
    $key = if ($added) {'ToastQueueAdded'} else {'ToastQueueRemoved'}
    $name = [char]0x200E + $package.name + [char]0x200E
    Show-BarqToast 'Success' ((Get-Text $key) -f $name)
})
$ui.WingetQueueClear.Add_Click({
    $wingetQueue.Clear()
    Update-Window
    Show-QueueFeedback
    Show-BarqToast 'Success' (Get-Text 'ToastQueueCleared')
})
$ui.WingetBatchInstall.Add_Click({ Open-BarqWinget 'InstallBatch' })
$ui.WingetRetry.Add_Click({ Open-BarqWinget -Retry })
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
            $script:maintenance = & $worker -Source $Source -DataRoot $DataRoot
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
        Set-BarqClipboardText $script:maintenance.executable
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
    if (Test-BarqVisitVerifiedTweak $Status) { $script:visitVerifiedTweaks[$Id] = $Status }
    $script:status = $Status
}

$ui.ExportVisitReceipt.Add_Click({
    if ($script:work) { return }
    $dialog = [Microsoft.Win32.SaveFileDialog]::new()
    $dialog.Filter = 'HTML (*.html)|*.html'
    $dialog.DefaultExt = '.html'
    $dialog.FileName = 'Barq Visit.html'
    $dialog.OverwritePrompt = $false
    if (!$dialog.ShowDialog($window)) { return }
    $temporary = ''
    try {
        if ([IO.Path]::GetExtension($dialog.FileName) -ine '.html') { throw 'Choose an HTML filename.' }
        $inputs = @{
            Language=$script:language; Resources=$resources[$script:language]
            PackageCatalog=$wingetCatalog; TweakCatalog=$tweakCatalog
            WinGetAttempts=$script:visitWinGetAttempts.ToArray()
            TweakResults=$script:tweakResults; VerifiedTweaks=$script:visitVerifiedTweaks
            SelectedTweaks=@($tweakOrder | Where-Object { $script:tweakSelection.Contains($_) })
            FollowUp=@(Get-BarqFullTweakFollowUp $fullTweakFollowUpDataRoot $fullTweakRecoveryRoot)
        }
        $html = New-BarqVisitReceiptHtml @inputs
        $temporary = Join-Path ([IO.Path]::GetDirectoryName($dialog.FileName)) ('.Barq-Visit-' + [guid]::NewGuid().ToString('N') + '.tmp')
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes($html)
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        [IO.File]::Move($temporary,$dialog.FileName)
        $script:status = 'VisitReceiptSaved'
    } catch {
        $script:status = 'VisitReceiptError'
        Write-BarqError $DataRoot 'ExportVisitReceipt' $_.Exception
    } finally {
        if ($temporary -and [IO.File]::Exists($temporary)) {
            try { [IO.File]::Delete($temporary) } catch { Write-BarqError $DataRoot 'ExportVisitReceipt' $_.Exception }
        }
        Update-Window
    }
})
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
function Get-DisplayTimeoutLabel([uint32]$Seconds) {
    if ($Seconds -eq 0) { return Get-Text 'DisplayTimeoutNever' }
    if ($Seconds % 60 -eq 0) { return (Get-Text 'DisplayTimeoutMinutes') -f ($Seconds / 60) }
    (Get-Text 'DisplayTimeoutSeconds') -f $Seconds
}

function Show-CatalogTweak($Entry) {
    Add-Finding (Get-Text $Entry.Label) '' -Heading
    Add-Finding (Get-Text $Entry.Warning) ''
    Add-Finding (Get-Text $Entry.Scope) (Get-Text $Entry.Restart)
    if ($Entry.Category -eq 'Experimental') { Add-Finding (Get-Text 'TweakPerformanceUnproven') '' -Heading }
    $observed = $script:maintenance
    switch ($Entry.State) {
        'Setting' {
            $displayTimeout = $Entry.Target -in 'DisplayTimeoutAc','DisplayTimeoutDc'
            if ($displayTimeout) { $labels = @() }
            elseif ($Entry.Target -eq 'PointerPrecision') { $labels = @('Off','On') }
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
                if ($displayTimeout -or $Entry.Target -in 'PcieAc','PcieDc') {
                    Add-Finding (Get-Text 'PowerPlans') $observed.state.target -Technical
                    Add-Finding (Get-Text 'TweakStoredOnly') ''
                }
                $currentLabel = if ($displayTimeout) { Get-DisplayTimeoutLabel $observed.state.display }
                    else { Get-Text $labels[$observed.state.display] }
                Add-Finding $currentLabel ''
                $restorePreview = ''
                if ($displayTimeout -and $null -ne $observed.originalSeconds) {
                    $originalLabel = Get-DisplayTimeoutLabel $observed.originalSeconds
                    Add-Finding (Get-Text 'DisplayTimeoutOriginal') $originalLabel
                    $restorePreview = '{0} {1} {2}' -f $currentLabel,[char]0x2192,$originalLabel
                }
                if ($observed.canApply) {
                    $choices = if ($displayTimeout) { $observed.choices } else { 0..($labels.Count - 1) }
                    foreach ($choice in $choices) {
                        if ($choice -eq $observed.state.display) { continue }
                        $choiceLabel = if ($displayTimeout) { Get-DisplayTimeoutLabel $choice } else { Get-Text $labels[$choice] }
                        $preview = '{0} {1} {2}' -f $currentLabel,[char]0x2192,$choiceLabel
                        Add-TweakButton ((Get-Text 'TweakApplyChoice') -f $preview) @{
                            id=$Entry.Id; handler=$Entry.Apply; expected=$observed.token; desired=$choice; preview=$preview
                        } {
                            param($sender,$eventArgs)
                            $data = $sender.Tag
                            Invoke-CatalogAction $data.id $data.handler @{Expected=$data.expected; Desired=$data.desired} $data.preview
                        }
                    }
                }
                if ($observed.canRestore) {
                    Add-TweakButton (Get-Text 'TweakRestoreChoice') @{id=$Entry.Id; handler=$Entry.Undo; preview=$restorePreview} {
                        param($sender,$eventArgs)
                        Invoke-CatalogAction $sender.Tag.id $sender.Tag.handler @{} $sender.Tag.preview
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
            if ($Setting -ceq 'Extensions' -and (!$option -or !$option.canApply -or $option.hasRecovery)) { return }
            $target = Get-ExplorerOptionTarget $option
            if ($Setting -ceq 'Extensions') {
                $details = (Get-Text 'ExplorerExtensionsTransition') -f (Get-Text "Explorer$($option.state)"),(Get-Text "Explorer$target")
                if (!(Confirm-BarqAction 'ExplorerOptions' 'ExplorerExtensionsConfirmApply' '' $details)) { return }
            }
            (& $engine -Action Apply -Setting $Setting -Value $target -Expected $option.state -Confirm:$false).status
        } elseif ($Action -eq 'Restore') {
            if ($Setting -ceq 'Extensions') {
                $option = $script:maintenance | Where-Object setting -CEQ $Setting
                if (!$option -or !$option.canApply -or !$option.hasRecovery -or
                    !(Confirm-BarqAction 'ExplorerRestoreExtensions' 'ExplorerExtensionsConfirmRestore')) { return }
            }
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
$window.Add_Closed({
    $toastTimer.Stop()
    $wingetRunTimer.Stop()
    if ($script:wingetWindow) { $script:wingetWindow.Dispose() }
})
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
$ui.Navigation.SelectedItem = if ($InitialTweak -and !$SmokeDirectory) { $ui.TweaksTab } else { $ui.AppsTab }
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
    $target = if ($ui.AppQueue.IsVisible) { $ui.QueueHeading }
        elseif ($ui.WingetReadinessPanel.IsVisible) { $ui.WingetReadinessCheck }
        else { $ui.ResultsTitle }
    $null = $target.Focus()
    if ($target -eq $ui.QueueHeading) {
        $height = [Math]::Min($ui.AppQueue.ActualHeight, $ui.WorkspaceScroll.ViewportHeight)
        $ui.AppQueue.BringIntoView([Windows.Rect]::new(0,0,$ui.AppQueue.ActualWidth,$height))
    } else { $target.BringIntoView() }
})
$fields.scenario.Add_SelectionChanged({
    if ($fields.scenario.SelectedItem -and $fields.scenario.SelectedItem.Tag -ceq 'PrivateCreative') {
        $ui.TestConditions.IsExpanded = $true
    }
})
$window.Add_PreviewKeyDown({
    param($sender,$eventArgs)
    if ($eventArgs.Key -eq 'Escape' -and $ui.ToastCard.IsKeyboardFocusWithin) {
        Hide-BarqToast
        $eventArgs.Handled = $true
    } elseif ($eventArgs.Key -in 'F','K' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control' -and $ui.NavigationSearch.IsEnabled) {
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
if ($InitialTweak -and !$SmokeDirectory) {
    Select-BarqSection 'Tweaks'
    Open-TweakById $InitialTweak
} else { Select-BarqSection 'Apps' }

if ($SmokeDirectory) {
    $smokePath = Join-Path $PSScriptRoot 'lab\Barq.WindowSmoke.ps1'
    if (![IO.File]::Exists($smokePath)) { throw 'The WPF smoke harness is available through Verify-Barq.ps1 or the Cleanup Lab.' }
    . $smokePath -SmokeAppRoot $PSScriptRoot
    return
}
$null = $window.ShowDialog()

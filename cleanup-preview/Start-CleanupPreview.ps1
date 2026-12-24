#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Window','Preview','StorageSense')][string]$Action='Window',
    [ValidateRange(14,365)][int]$MinimumAgeDays=14,
    [ValidateSet('en','ar')][string]$Language
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$bundleRoot = $PSScriptRoot
if ((Split-Path -Leaf $bundleRoot) -ceq 'cleanup-preview' -and
    ![IO.File]::Exists((Join-Path $bundleRoot 'lib\Barq.Cleanup.psm1'))) {
    $bundleRoot = Split-Path -Parent $bundleRoot
}
$storageSenseUri = 'ms-settings:storagepolicies'
if ($Action -eq 'StorageSense') {
    $opened = $PSCmdlet.ShouldProcess('Windows Storage Sense','Open settings')
    if ($opened) {
        $launch = [Diagnostics.ProcessStartInfo]::new($storageSenseUri)
        $launch.UseShellExecute = $true
        $process = [Diagnostics.Process]::Start($launch)
        if ($process) { $process.Dispose() }
    }
    return [pscustomobject]@{uri=$storageSenseUri; opened=$opened}
}
if ($Action -eq 'Preview') {
    Import-Module (Join-Path $bundleRoot 'lib\Barq.Cleanup.psm1')
    $profilePath = [Environment]::GetFolderPath('LocalApplicationData')
    $root = Resolve-BarqCleanupRoot (Join-Path $profilePath 'Temp')
    $plan = New-BarqCleanupPlan $root $MinimumAgeDays
    $stats = Get-BarqCleanupPreviewStats $plan
    return [pscustomobject]@{status=$plan.scanStatus; count=$stats.count; logicalBytes=$stats.logicalBytes
        minimumAgeDays=$plan.minimumAgeDays; scannedEntries=$plan.scannedEntries; skippedEntries=$plan.skippedEntries; sample=$stats.sample}
}

Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$locales = @{}
foreach ($code in 'en','ar') {
    $locales[$code] = [IO.File]::ReadAllText((Join-Path $bundleRoot "ui/$code.json")) | ConvertFrom-Json
}
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="560" Height="560" MinWidth="360" MinHeight="390"
        FontFamily="Segoe UI" FontSize="14" WindowStartupLocation="CenterScreen">
    <ScrollViewer VerticalScrollBarVisibility="Auto">
        <StackPanel Margin="20">
            <DockPanel Margin="0,0,0,12">
                <ComboBox x:Name="LanguageChoice" DockPanel.Dock="Right" MinWidth="88"
                          DisplayMemberPath="label" SelectedValuePath="id" VerticalAlignment="Center"/>
                <TextBlock x:Name="Heading" FontSize="23" FontWeight="SemiBold" TextWrapping="Wrap"/>
            </DockPanel>
            <TextBlock x:Name="Scope" TextWrapping="Wrap" Margin="0,0,0,14"/>
            <WrapPanel VerticalAlignment="Center">
                <Label x:Name="AgeLabel" Target="{Binding ElementName=AgeChoice}" VerticalAlignment="Center"/>
                <ComboBox x:Name="AgeChoice" DisplayMemberPath="label" SelectedValuePath="days" MinWidth="88" Margin="0,3,8,3"/>
                <Button x:Name="Scan" Padding="12,5" Margin="0,3,0,3"/>
            </WrapPanel>
            <TextBlock x:Name="Summary" TextWrapping="Wrap" Margin="0,10,0,5"/>
            <TextBlock x:Name="SelectionHint" TextWrapping="Wrap" Visibility="Collapsed" Margin="0,0,0,5"/>
            <ListBox x:Name="Samples" MaxHeight="180" Visibility="Collapsed" FontFamily="Consolas"
                     SelectionMode="Extended" DisplayMemberPath="label" VirtualizingPanel.IsVirtualizing="True"
                     FlowDirection="LeftToRight" ScrollViewer.HorizontalScrollBarVisibility="Auto"/>
            <WrapPanel Margin="0,5,0,0">
                <Button x:Name="RemoveFiles" Visibility="Collapsed" Padding="12,5" Margin="0,0,6,0"/>
                <Button x:Name="CancelRemoval" Visibility="Collapsed" Padding="12,5"/>
            </WrapPanel>
            <Separator Margin="0,13,0,10"/>
            <TextBlock x:Name="StorageScope" TextWrapping="Wrap"/>
            <Button x:Name="Storage" HorizontalAlignment="Left" Padding="12,5" Margin="0,8,0,0"/>
            <TextBlock x:Name="Status" TextWrapping="Wrap" Margin="0,10,0,0" AutomationProperties.LiveSetting="Polite"/>
        </StackPanel>
    </ScrollViewer>
</Window>
'@
$stringReader = [IO.StringReader]::new($xaml)
$reader = [Xml.XmlReader]::Create($stringReader)
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose(); $stringReader.Dispose() }
$ui = @{}
foreach ($name in 'LanguageChoice','Heading','Scope','AgeLabel','AgeChoice','Scan','Summary','Samples','StorageScope','Storage','Status',
    'SelectionHint','RemoveFiles','CancelRemoval') {
    $ui[$name] = $window.FindName($name)
}
if (!$Language) { $Language = if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'ar') {'ar'} else {'en'} }
$ui.LanguageChoice.ItemsSource = @(
    [pscustomobject]@{id='en'; label=$locales.en.CleanupHelperEnglish}
    [pscustomobject]@{id='ar'; label=$locales.ar.CleanupHelperArabic}
)
$ui.LanguageChoice.SelectedValue = $Language
$script:preview = $null
$script:result = $null
$script:work = $null
$script:pending = $null
$script:workKind = ''
$script:cancel = $null
$script:message = ''
$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(160)
$entry = $PSCommandPath
$cleanupModule = Join-Path $bundleRoot 'lib\Barq.CustomerCleanup.psm1'
$allowRemoval = !$WhatIfPreference

function Update-CleanupSelection {
    $ui.RemoveFiles.IsEnabled = $allowRemoval -and !$script:work -and $script:preview -and
        $script:preview.canRemove -and $ui.Samples.SelectedItems.Count -gt 0 -and
        $script:preview.minimumAgeDays -eq $ui.AgeChoice.SelectedValue
}

function Set-CleanupCandidateRows {
    $ui.Samples.ItemsSource = @(if ($script:preview) {
        $root = $script:preview.plan.root
        $script:preview.plan.candidates | Sort-Object @{Expression='bytes';Descending=$true},number | ForEach-Object {
            $path = $_.path.Substring($root.Length + 1)
            [pscustomobject]@{number=$_.number; label=('{0} B   {1}' -f $_.bytes,$path)}
        }
    })
    $ui.Samples.UnselectAll()
}

function Update-CleanupPreviewWindow {
    $languageId = [string]$ui.LanguageChoice.SelectedValue
    $messages = $locales[$languageId]
    $window.FlowDirection = if ($languageId -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
    $window.Title = $messages.CleanupHelperTitle
    $ui.Heading.Text = $messages.CleanupHelperTitle
    $ui.Scope.Text = $messages.CleanupHelperScope
    $ui.AgeLabel.Content = $messages.CleanupHelperAge
    [Windows.Automation.AutomationProperties]::SetName($ui.LanguageChoice,$messages.CleanupHelperLanguage)
    $days = if ($ui.AgeChoice.SelectedValue) { [int]$ui.AgeChoice.SelectedValue }
        elseif ($script:MinimumAgeDays -in 14,30,60,90) { $script:MinimumAgeDays }
        else { 14 }
    $ui.AgeChoice.ItemsSource = @(14,30,60,90 | ForEach-Object {
        [pscustomobject]@{days=$_; label=($messages.CleanupHelperDays -f $_)}
    })
    $ui.AgeChoice.SelectedValue = $days
    $ui.Scan.Content = $messages.CleanupHelperScan
    $ui.StorageScope.Text = $messages.CleanupHelperStorageScope
    $ui.Storage.Content = $messages.CleanupHelperStorage
    $ui.RemoveFiles.Content = $messages.CleanupHelperRemove
    $ui.CancelRemoval.Content = $messages.CleanupHelperCancelRemoval
    $ui.Status.Text = if ($script:message) { $messages.PSObject.Properties[$script:message].Value } else { '' }
    $busy = $null -ne $script:work
    $ui.Scan.IsEnabled = !$busy
    $ui.AgeChoice.IsEnabled = !$busy
    $ui.Samples.IsEnabled = !$busy
    $ui.Summary.Text = if ($script:preview) {
        $summary = $messages.CleanupHelperSummary -f $script:preview.count,$script:preview.logicalBytes,$script:preview.minimumAgeDays
        if ($script:preview.status -eq 'Partial') { $summary += ' ' + $messages.CleanupHelperPartial }
        $summary
    } elseif ($script:result) {
        $messages.CleanupHelperRemovedSummary -f $script:result.removed,$script:result.items.Count,$script:result.logicalBytes
    } else { '' }
    if ($script:result) {
        $ui.Samples.ItemsSource = @($script:result.items | ForEach-Object {
            $label = $messages.PSObject.Properties["CleanupHelperOutcome$($_.status)"]
            [pscustomobject]@{label=('{0}   {1}' -f $_.relativePath,$(if ($label) {$label.Value} else {$messages.CleanupHelperOutcomeUnavailable}))}
        })
    }
    $ui.Samples.Visibility = if ($ui.Samples.Items.Count) {'Visible'} else {'Collapsed'}
    $ui.SelectionHint.Visibility = if ($script:preview -and $ui.Samples.Items.Count) {'Visible'} else {'Collapsed'}
    $ui.SelectionHint.Text = if ($script:preview -and $script:preview.canRemove -and $allowRemoval) {
        $messages.CleanupHelperSelectHint
    } else { $messages.CleanupHelperRemoveUnavailable }
    $ui.RemoveFiles.Visibility = if ($script:preview -and $script:preview.canRemove -and $allowRemoval -and $ui.Samples.Items.Count) {
        'Visible'
    } else { 'Collapsed' }
    $ui.CancelRemoval.Visibility = if ($busy -and $script:workKind -eq 'Apply') {'Visible'} else {'Collapsed'}
    $ui.CancelRemoval.IsEnabled = $null -ne $script:cancel -and !$script:cancel.IsCancellationRequested
    Update-CleanupSelection
}

function Start-CleanupWork([string]$Kind,[int[]]$Selection) {
    $script:workKind = $Kind
    try {
        $script:work = [PowerShell]::Create()
        $script:work.Runspace = [runspacefactory]::CreateRunspace()
        $script:work.Runspace.ApartmentState = 'STA'
        $script:work.Runspace.Open()
        $worker = {
            param($Module,$Kind,$Days,$Plan,$Selection,$Token)
            $ErrorActionPreference = 'Stop'
            Import-Module $Module
            if ($Kind -eq 'Apply') { Invoke-BarqCustomerCleanup -Plan $Plan -Select $Selection -CancellationToken $Token -Confirm:$false }
            else { New-BarqCustomerCleanupReview -MinimumAgeDays $Days }
        }
        $plan = if ($script:preview) { $script:preview.plan }
        $token = if ($script:cancel) { $script:cancel.Token } else { [Threading.CancellationToken]::None }
        $null = $script:work.AddScript($worker.ToString()).AddArgument($cleanupModule).AddArgument($Kind).
            AddArgument([int]$ui.AgeChoice.SelectedValue).AddArgument($plan).AddArgument($Selection).AddArgument($token)
        $script:pending = $script:work.BeginInvoke()
        $script:message = if ($Kind -eq 'Apply') { 'CleanupHelperRemoving' } else { 'CleanupHelperScanning' }
        $timer.Start()
    } catch {
        Close-CleanupWork
        $script:message = if ($Kind -eq 'Apply') { 'CleanupHelperRemoveError' } else { 'CleanupHelperScanError' }
    }
    Update-CleanupPreviewWindow
}

function Close-CleanupWork {
    if ($script:work) {
        $space = $script:work.Runspace
        $script:work.Dispose()
        if ($space) { $space.Dispose() }
    }
    if ($script:cancel) { $script:cancel.Dispose() }
    $script:work = $null
    $script:pending = $null
    $script:cancel = $null
}

$ui.LanguageChoice.Add_SelectionChanged({ Update-CleanupPreviewWindow })
$ui.AgeChoice.Add_SelectionChanged({
    $days = $ui.AgeChoice.SelectedValue
    if (!$days -or $script:work -or !$script:preview -or $script:preview.minimumAgeDays -eq $days) { return }
    $script:preview = $null
    $script:message = ''
    Set-CleanupCandidateRows
    Update-CleanupPreviewWindow
})
$ui.Samples.Add_SelectionChanged({ Update-CleanupSelection })
$ui.Scan.Add_Click({
    if ($script:work) { return }
    $script:preview = $null
    $script:result = $null
    Set-CleanupCandidateRows
    Start-CleanupWork 'Preview'
})
$ui.RemoveFiles.Add_Click({
    if ($script:work -or !$ui.RemoveFiles.IsEnabled) { return }
    $selection = @($ui.Samples.SelectedItems | ForEach-Object number)
    $messages = $locales[[string]$ui.LanguageChoice.SelectedValue]
    $options = if ($ui.LanguageChoice.SelectedValue -ceq 'ar') {
        [Windows.MessageBoxOptions]::RtlReading -bor [Windows.MessageBoxOptions]::RightAlign
    } else { [Windows.MessageBoxOptions]::None }
    $answer = [Windows.MessageBox]::Show($window,($messages.CleanupHelperRemoveConfirm -f $selection.Count),
        $messages.CleanupHelperRemove,[Windows.MessageBoxButton]::YesNo,[Windows.MessageBoxImage]::Warning,[Windows.MessageBoxResult]::No,$options)
    if ($answer -ne [Windows.MessageBoxResult]::Yes) { return }
    $script:cancel = [Threading.CancellationTokenSource]::new()
    Start-CleanupWork 'Apply' $selection
})
$ui.CancelRemoval.Add_Click({
    if ($script:cancel) { $script:cancel.Cancel(); Update-CleanupPreviewWindow }
})
$timer.Add_Tick({
    if (!$script:pending -or !$script:pending.IsCompleted) { return }
    $timer.Stop()
    try {
        $results = $script:work.EndInvoke($script:pending)
        if ($script:work.HadErrors -or $results.Count -ne 1) { throw 'Cleanup preview failed.' }
        if ($script:workKind -eq 'Apply') { $script:result = $results[0] }
        else { $script:preview = $results[0] }
        $script:message = ''
    } catch {
        $script:message = if ($script:workKind -eq 'Apply') { 'CleanupHelperRemoveError' } else { 'CleanupHelperScanError' }
    }
    finally {
        if ($script:workKind -eq 'Apply') { $script:preview = $null }
        Close-CleanupWork
        Set-CleanupCandidateRows
        Update-CleanupPreviewWindow
    }
})
$ui.Storage.Add_Click({
    try {
        $null = & $entry -Action StorageSense
        $script:message = 'CleanupHelperStorageOpened'
    } catch { $script:message = 'CleanupHelperStorageError' }
    Update-CleanupPreviewWindow
})
$window.Add_Closing({ param($sender,$eventArgs) if ($script:work) { $eventArgs.Cancel = $true } })
Update-CleanupPreviewWindow
$null = $window.ShowDialog()

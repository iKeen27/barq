#requires -Version 5.1
param([Parameter(Mandatory)][string]$SmokeAppRoot)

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
        if (@($wingetCatalog | Where-Object { if ([IO.File]::Exists((Join-Path $appIconDirectory ($_.id + '.png')))) { !$_.icon -or $_.icon.PixelWidth -ne 64 -or $_.icon.PixelHeight -ne 64 } else { $_.icon } }).Count -or
            $ui.AppIcon.Source -ne $ui.WingetPackage.SelectedItem.icon) {
            throw 'Each packaged app icon must load and the window must show it in the selection panel.'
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
            $candidate = & (Join-Path $SmokeAppRoot "$id.ps1")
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
            if ($script:status -ne 'ObsScenePreviewed' -or $ui.ObsPrepare.Visibility -ne 'Visible' -or
                $script:maintenance.requiredBytes -le 0 -or $null -eq $script:maintenance.availableBytes) {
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
                if ($section -eq 'Apps') {
                    $originalReadiness = $script:wingetReadiness
                    $originalRun = $script:wingetRun
                    $originalRunStatus = $script:wingetRunStatus
                    $wingetRunTimer.Stop()
                    try {
                        $script:wingetReadiness = @{client='WingetInstallerUnregistered'; source='WingetSourceNotChecked'}
                        Update-Window
                        if (!$ui.WingetReadinessPanel.IsVisible -or !$ui.WingetInstallerHelp.IsVisible -or
                            !$ui.WingetQueueOpen.IsEnabled -or $ui.WingetClientState.Text -cne (Get-Text 'WingetInstallerUnregistered')) {
                            throw "App Installer guidance or offline catalog controls failed in $($script:language)."
                        }
                        $script:wingetReadiness = @{client='WingetClientResponded'; source='WingetSourceResponded'}
                        Update-Window
                        if ($ui.WingetInstallerHelp.Visibility -ne 'Collapsed' -or $ui.WingetSourceGuidance.Visibility -ne 'Collapsed' -or
                            $ui.WingetClientState.Text -cne (Get-Text 'WingetReadinessResponded')) {
                            throw "WinGet ready-state preview failed in $($script:language)."
                        }
                        $script:wingetRun = @{action='InstallBatch'; rows=@(
                            @{id='Mozilla.Firefox'; outcome='Verified'; installed='Installed'},
                            @{id='VideoLAN.VLC'; outcome='Pending'; installed='Unknown'}
                        )}
                        $script:wingetRunStatus = 'WingetRunIncomplete'
                        Update-Window
                        $window.UpdateLayout()
                        $findingText = @(foreach ($finding in $ui.Findings.Children) {
                            if ($finding -is [Windows.Controls.TextBlock]) {
                                foreach ($inline in $finding.Inlines) {
                                    if ($inline -is [Windows.Documents.Run]) { $inline.Text }
                                }
                            }
                        }) -join ' '
                        if (!$ui.WingetRetry.IsVisible -or $ui.WingetRetry.Content -cne (Get-Text 'WingetRetry') -or
                            !$findingText.Contains((Get-Text 'WingetOutcomeIncomplete'))) {
                            throw "WinGet result check failed in $($script:language). Retry visible: $($ui.WingetRetry.IsVisible). Findings: $findingText"
                        }
                    } finally {
                        $script:wingetReadiness = $originalReadiness
                        $script:wingetRun = $originalRun
                        $script:wingetRunStatus = $originalRunStatus
                        $wingetRunTimer.Start()
                        Update-Window
                    }
                } elseif ($section -eq 'Tweaks') {
                    if (!$ui.ExportVisitReceipt.IsVisible -or !$ui.ExportVisitReceipt.IsEnabled -or
                        $ui.ExportVisitReceipt.Content -cne (Get-Text 'ExportVisitReceipt')) {
                        throw "Visit receipt export is unavailable in $($script:language)."
                    }
                    $observed = @{state=@{display=1}; canApply=$true; canRestore=$false; token='Fixture'; reason=''; serviceSummary='Running / Automatic'}
                    Assert-SmokeTweakActions 'SysMain' $observed 'SettingApply'
                    $observed.state.display = 0
                    $observed.canApply = $false
                    $observed.canRestore = $true
                    Assert-SmokeTweakActions 'Mpo' $observed 'SettingRestore'
                    $timeout = @{state=@{display=367; target='c4b5fed3-beb2-4b3e-a98a-afb798907aed'}
                        choices=@(0); canApply=$true; canRestore=$false; originalSeconds=$null; token='Fixture'; reason=''}
                    Assert-SmokeTweakActions 'DisplayTimeoutAc' $timeout 'SettingApply'
                    $timeout.state.display = 600
                    $timeout.canApply = $false
                    $timeout.canRestore = $true
                    $timeout.originalSeconds = 0
                    Assert-SmokeTweakActions 'DisplayTimeoutDc' $timeout 'SettingRestore'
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

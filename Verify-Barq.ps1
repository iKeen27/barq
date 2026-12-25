#requires -Version 5.1
[CmdletBinding()]
param([string]$OutputDirectory)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
if (!$OutputDirectory) {
    $OutputDirectory = Join-Path (Join-Path $PSScriptRoot '.verification') ([guid]::NewGuid().ToString('N'))
}
$output = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
$script:passed = 0
function Assert-Check([string]$Name, [bool]$Condition) {
    if (!$Condition) { throw "FAIL $Name" }
    $script:passed++
    Write-Host "PASS $Name"
}
function Assert-Rejected([string]$Name, [scriptblock]$Command) {
    $rejected = $false
    try { & $Command | Out-Null } catch { $rejected = $true }
    Assert-Check $Name $rejected
}
function Get-SettingsSnapshot {
    # Read representative tuning settings without writing registry, policy, service or power configuration.
    $reads = [ordered]@{
        'HKCU:\Software\Microsoft\GameBar'=@('AutoGameModeEnabled','AllowAutoGameMode')
        'HKCU:\System\GameConfigStore'=@('GameDVR_Enabled')
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'=@('AppCaptureEnabled')
        'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'=@('HwSchMode')
        'HKLM:\SYSTEM\CurrentControlSet\Services\WSearch'=@('Start')
        'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend'=@('Start')
    }
    $snapshot = [ordered]@{}
    foreach ($path in $reads.Keys) {
        foreach ($name in $reads[$path]) {
            $key = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
            $snapshot[$name] = if ($key) { $key.GetValue($name) } else { $null }
        }
    }
    $snapshot.power = (& (Join-Path ([Environment]::SystemDirectory) 'powercfg.exe') /getactivescheme | Out-String).Trim()
    $snapshot | ConvertTo-Json -Compress
}
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Inspect.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Report.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Collect.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.StartupPolicy.psm1')

$protected = Get-BarqStartupReview -Source Logon -Name 'EpicGamesLauncher' -Executable 'C:\Games\EpicGamesLauncher.exe' -Publisher 'Epic Games'
Assert-Check 'Epic startup inventory flags a protected dependency' (
    $protected.protection -eq 'Protected' -and 'EpicOrFortnite' -in $protected.reasons -and $protected.disposition -eq 'ReportOnly')
$tasks = @{
    Source='ScheduledTask'; Name='Fixture Task'; Executable='C:\Tools\Example.exe'; Publisher='Fixture'
    TriggerTypes=@('MSFT_TaskLogonTrigger'); TriggerDetailsKnown=$true
}
$unknownDemand = Get-BarqStartupReview @tasks -AllowDemandStart $null
$disabledDemand = Get-BarqStartupReview @tasks -AllowDemandStart $false
$enabledDemand = Get-BarqStartupReview @tasks -AllowDemandStart $true
Assert-Check 'Startup review preserves the three demand-start states and keeps tasks report-only' (
    $unknownDemand.demandStart -eq 'Unknown' -and $disabledDemand.demandStart -eq 'Disabled' -and
    $enabledDemand.demandStart -eq 'Enabled' -and $disabledDemand.disposition -eq 'ReportOnly' -and
    'DemandStartNotVerifiedDisabled' -in $unknownDemand.reasons -and 'DemandStartNotVerifiedDisabled' -notin $disabledDemand.reasons)
$tasks.TriggerTypes += 'MSFT_TaskDailyTrigger'
$mixed = Get-BarqStartupReview @tasks -AllowDemandStart $false
Assert-Check 'Mixed logon and other task triggers remain report-only' (
    $mixed.triggerScope -eq 'OtherOrMixed' -and 'TaskNotLimitedToBootOrLogon' -in $mixed.reasons)

$guid = '381b4222-f694-41f0-9685-ff5bb260df2e'
Assert-Check 'Historical GUID parser ignores localized plan labels' ((ConvertFrom-BarqPowerPlan "Energieschema-GUID: $guid (Ausbalanciert)") -ceq $guid)
Assert-Check 'No invented GUID on unexpected native output' ($null -eq (ConvertFrom-BarqPowerPlan 'unavailable'))
Assert-Rejected 'Creative requires warm-up confirmation' { ConvertTo-BarqConditions @{scenario='PrivateCreative'} }
Assert-Rejected 'Invalid capture duration is rejected' { ConvertTo-BarqConditions @{durationSeconds=0} }
Assert-Rejected 'An OBS count cannot exceed its total' { ConvertTo-BarqEvidence @{obsRenderingMissed=5; obsRenderingTotal=4} }
Assert-Rejected 'Footage estimate must agree with its frame count' {
    ConvertTo-BarqEvidence @{physicalInputToScreenMs=2; physicalMethod='VerifiedHighSpeedFootageEstimate'; cameraFps=240; cameraFrameIntervals=6}
}
$evidence = ConvertTo-BarqEvidence @{
    gamePingMs=30; obsRenderingMissed=4; obsRenderingTotal=900; obsEncodingSkipped=1; obsEncodingTotal=900
    controllerReportRateHz=500; buttonToPcMs=4; instrumentedPcMs=9; physicalInputToScreenMs=25
    physicalMethod='VerifiedHighSpeedFootageEstimate'; cameraFps=240; cameraFrameIntervals=6; comment='C:\Users\private\raw.txt'
}
Assert-Check 'External evidence separates in-game, OBS rendering, OBS encoding and physical latency' (
    $evidence.gameNet.pingMs -eq 30 -and $evidence.obs.rendering.missedFrames -eq 4 -and
    $evidence.obs.encoding.skippedFrames -eq 1 -and $evidence.responsiveness.physicalInputToScreenMs -eq 25)
Assert-Check 'Operator evidence discards arbitrary text' (($evidence | ConvertTo-Json -Depth 5) -notmatch 'raw.txt')
$csv = Join-Path $output 'synthetic-frames.csv'
$otherCsv = Join-Path $output 'ambiguous-frames.csv'
$invariant = [Globalization.CultureInfo]::InvariantCulture
$rows = @(for ($i=0; $i -le 600; $i++) {
    $time = ($i/60).ToString('F6',$invariant)
    if ($i -eq 300) { "12,0xABC,$time,42" } else { "12,0xABC,$time,16.667" }
})
$header = 'ProcessID,SwapChainAddress,TimeInSeconds,MsBetweenPresents'
[IO.File]::WriteAllLines($csv,[string[]](@($header) + $rows + '13,0x11,1.0,99'))
[IO.File]::WriteAllLines($otherCsv,[string[]](@($header) + $rows + @($rows -replace '0xABC','0xBCD')))
$frames = Read-BarqFrames $csv 12 10 144
Assert-Check 'Dominant valid stream yields frame metrics and spike timing' (
    $frames.status -eq 'Observed' -and $frames.sampleCount -eq 600 -and $frames.p99Ms -eq 16.667 -and
    $frames.maxMs -eq 42 -and $frames.spikeCount -eq 1 -and $frames.spikes[0].offsetSeconds -eq 5)
Assert-Check 'Absent or short frame streams stay unavailable' (
    (Read-BarqFrames $csv 13 10 144).status -eq 'InsufficientFrames' -and
    (Read-BarqFrames $csv 12 30 144).status -eq 'InsufficientFrames')
Assert-Check 'Ambiguous swap chains stay unavailable' ((Read-BarqFrames $otherCsv 12 10 144).status -eq 'AmbiguousStream')

$settings = Get-SettingsSnapshot
$bundle = & (Join-Path $PSScriptRoot 'Build-Barq.ps1') -OutputDirectory $output
$extract = Join-Path $output 'Extracted Barq Measure'
Expand-Archive -LiteralPath $bundle.FullName -DestinationPath $extract
$wingetControl = Join-Path $extract 'WingetCatalog.ps1'
$catalog = @(& $wingetControl)
$appIconDirectory = Join-Path $extract 'ui\app-icons'
$expectedIconIds = @($catalog.id | Where-Object { [IO.File]::Exists((Join-Path $PSScriptRoot "ui\app-icons\$_.png")) })
$expectedIcons = @($expectedIconIds | ForEach-Object { Join-Path $appIconDirectory ($_ + '.png') })
$expectedFiles = 53 + $expectedIcons.Count
$tweakCatalogFile = Join-Path $extract 'lib\Barq.Tweaks.psd1'
$bundledFiles = @(Get-ChildItem -LiteralPath $extract -File -Recurse)
Assert-Check 'Extracted bundle has only allowlisted sections and files' (
    $bundledFiles.Count -eq $expectedFiles -and
    !@($bundledFiles | Where-Object {
        $_.FullName -cnotin ($expectedIcons + $tweakCatalogFile) -and $_.Extension -notin '.cmd','.ps1','.md','.psm1','.cs','.xaml','.json','.exe','.txt'
    }).Count -and
    !@($expectedIcons | Where-Object { ![IO.File]::Exists($_) }).Count -and
    ![IO.File]::Exists((Join-Path $extract 'lab\XboxAccessoryServiceQualification.ps1')) -and
    ![IO.File]::Exists((Join-Path $extract 'lab\Barq.WindowSmoke.ps1')) -and
    [IO.File]::Exists((Join-Path $appIconDirectory 'SOURCES.md')))
$gamingCatalog = (Import-PowerShellDataFile -LiteralPath $tweakCatalogFile).Entries
$locales = @('en','ar' | ForEach-Object {
    [IO.File]::ReadAllText((Join-Path $extract "ui\$_.json")) | ConvertFrom-Json
})
$missingLabels = @(foreach ($entry in $gamingCatalog) {
    foreach ($locale in $locales) {
        foreach ($key in @($entry.Label,$entry.Warning,$entry.Scope,$entry.Restart,$('TweakCategory' + $entry.Category))) {
            if (!$locale.PSObject.Properties[$key]) { $key }
        }
    }
})
Assert-Check 'Gaming catalog IDs are unique and both languages cover the catalog' (
    $gamingCatalog.Count -eq @($gamingCatalog.Id | Sort-Object -Unique).Count -and !$missingLabels.Count)
$captureModule = Import-Module (Join-Path $extract 'lib\Barq.Collect.psm1') -Force -PassThru
$captureFixture = Join-Path $output 'CaptureLaunchFixture.exe'
[IO.File]::Copy((Join-Path ([Environment]::SystemDirectory) 'cmd.exe'),$captureFixture)
$fixtureHash = (Get-FileHash -LiteralPath $captureFixture).Hash
$captureInfo = [Diagnostics.ProcessStartInfo]::new($captureFixture,'/d /c exit 0')
$captureInfo.UseShellExecute = $false
$captureInfo.CreateNoWindow = $true
$captureProcess = & $captureModule { param($Info,$Digest) Start-BarqVerifiedCapture $Info $Digest } $captureInfo $fixtureHash
try {
    Assert-Check 'Verified capture launcher starts a matching harmless fixture' (
        $captureProcess -and $captureProcess.WaitForExit(10000) -and $captureProcess.ExitCode -eq 0)
} finally { if ($captureProcess) { $captureProcess.Dispose() } }
$unexpected = & $captureModule { param($Info,$Digest) Start-BarqVerifiedCapture $Info $Digest } $captureInfo ('0' * 64)
Assert-Check 'Capture launcher rejects a different digest without starting a process' (!$unexpected)
$invalidExe = Join-Path $output 'InvalidCaptureFixture.exe'
[IO.File]::WriteAllText($invalidExe,'Fixture: this file is not executable.')
$invalidInfo = [Diagnostics.ProcessStartInfo]::new($invalidExe)
$invalidInfo.UseShellExecute = $false
Assert-Rejected 'Capture launcher reports a startup failure for a matching invalid executable' {
    & $captureModule { param($Info,$Digest) Start-BarqVerifiedCapture $Info $Digest } $invalidInfo (Get-FileHash -LiteralPath $invalidExe).Hash
}
foreach ($path in $captureFixture,$invalidExe) {
    $released = [IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $released.Dispose()
}
Assert-Check 'Capture launcher releases its executable handle on every outcome' $true
Import-Module (Join-Path $extract 'lib\Barq.Links.psm1')
$linksTestRoot = Join-Path $output 'Saved links'
$linksEntry = ConvertTo-BarqLink 'Example' 'https://example.com/help'
$linksState = Write-BarqLinks $linksTestRoot '' @($linksEntry)
Assert-Rejected 'Links reject a non-web address' { ConvertTo-BarqLink 'Invalid' 'file:///C:/test.txt' }
Assert-Rejected 'A stale links list cannot overwrite a newer revision' { Write-BarqLinks $linksTestRoot '' @() }
Assert-Check 'The current links list remains intact after a stale write' (
    (Read-BarqLinks $linksTestRoot).items[0].url -ceq $linksEntry.url)
$updateSnapshot = & (Join-Path $extract 'WindowsUpdate.ps1')
Assert-Check 'Windows Update keeps restart and history status independent and bounds the local history' (
    ($updateSnapshot.restartStatus -cin 'Observed','Unavailable','AccessDenied') -and
    ($updateSnapshot.historyStatus -cin 'Observed','Unavailable','AccessDenied') -and
    (($updateSnapshot.restartStatus -eq 'Observed') -eq ($updateSnapshot.restartRequired -is [bool])) -and
    $updateSnapshot.history.Count -le 8 -and
    !@($updateSnapshot.history | Where-Object { $_.dateUtc.Kind -ne [DateTimeKind]::Utc }).Count)
$modeControl = Join-Path $extract 'GameMode.ps1'
$mode = & $modeControl
Assert-Check 'Game Mode offers explicit On for recoverable originals and keeps recovery separate' (
    (!$mode.canApply -or ($mode.state -cin 'Default','Off' -and !$mode.hasRecovery)) -and
    (!$mode.canRestore -or ($mode.state -cin 'Default','On','Off' -and $mode.hasRecovery)))
Assert-Rejected 'Game Mode requires an explicit preview before Apply' { & $modeControl -Action Apply -Confirm:$false }
$xboxEntry = Join-Path $extract 'XboxStartup.ps1'
$xbox = & $xboxEntry
Assert-Check 'Xbox startup inspection only reports states of the matched Xbox package' (
    $xbox.state -cin 'XboxStartupUnknown','XboxStartupNotInstalled','XboxStartupUnconfigured','XboxStartupOff','XboxStartupOffByUser','XboxStartupOn','XboxStartupOffByPolicy','XboxStartupOnByPolicy' -and
    ($xbox.state -cin 'XboxStartupUnknown','XboxStartupNotInstalled' -or ($xbox.registered -and $xbox.version)))
Assert-Check 'Xbox startup rejects disabling without a matching preview' (
    (& $xboxEntry -Action Disable -Confirm:$false).status -ceq 'XboxStartupChanged')
Assert-Check 'Xbox startup only offers mutation for verified states' (
    (!$xbox.canDisable -or ($xbox.registered -and $xbox.state -ceq 'XboxStartupOn' -and !$xbox.hasRecovery)) -and
    (!$xbox.canRestore -or ($xbox.registered -and $xbox.hasRecovery -and $xbox.state -cin 'XboxStartupOn','XboxStartupOffByUser')))
$graphics = & (Join-Path $extract 'FortniteGraphics.ps1')
Assert-Check 'Fortnite graphics identifies readable per-app settings with a comparison token' (
    $graphics.preference -cin 'NotFound','Ambiguous','Unknown' -or
    ($graphics.executable -and $graphics.stateToken -cmatch '^(Absent|[0-9A-F]{64})$'))
$graphicsEntry = Join-Path $extract 'FortniteGraphics.ps1'
Assert-Rejected 'Fortnite graphics application requires an explicit preview' { & $graphicsEntry -Action Apply -Confirm:$false }
Assert-Check 'Fortnite graphics refuses an unrelated executable path' (
    (& $graphicsEntry -Action Apply -ExpectedPath 'C:\BarqFixture\Other.exe' -ExpectedToken Absent -Confirm:$false).status -ceq 'GraphicsChanged')
$recordingEntry = Join-Path $extract 'BackgroundRecording.ps1'
$recording = & $recordingEntry
$captureStates = 'On','Off','Unconfigured','Unknown'
Assert-Check 'Background recording reports preference, recording flag, and policy separately' (
    $recording.preference -cin $captureStates -and $recording.gameRecording -cin $captureStates -and $recording.policy -cin $captureStates)
Assert-Check 'Background recording rejects disabling without a current preview' (
    (& $recordingEntry -Action Disable -Confirm:$false).status -ceq 'RecordingChanged')
Assert-Check 'Background recording hides mutation if recorded conditions do not allow it' (
    (!$recording.canDisable -or ($recording.preference -ceq 'On' -and !$recording.hasRecovery)) -and
    (!$recording.canRestore -or ($recording.hasRecovery -and $recording.preference -cin 'On','Off')) -and
    ((!$recording.canDisable -and !$recording.canRestore) -or
    ($recording.policy -cin 'On','Unconfigured' -and $recording.gameRecording -cin 'On','Unconfigured')))
$powerControl = Join-Path $extract 'PowerPlan.ps1'
$power = & $powerControl
Assert-Check 'Standard power inventory resolves the active installed plan' (
    $power.status -ceq 'Observed' -and @($power.plans | Where-Object id -CEQ $power.active).Count -eq 1 -and
    (!$power.canApply -or (!$power.hasRecovery -and $power.active -cne $power.balanced -and $power.balanced -in $power.plans.id)) -and
    (!$power.canRestore -or $power.hasRecovery))
Assert-Rejected 'Power plan activation requires an explicit preview' { & $powerControl -Action ApplyBalanced -Confirm:$false }
Import-Module (Join-Path $extract 'lib\Barq.HagsTracking.psm1') -Force
$hagsData = Join-Path $output 'HAGS test state'
$hagsSample = @{bootTime='100'; windowsBuild='26100'; machineToken='Fixture'; savedOverride=$null; overrideStatus='Absent';
    adapters=@(@{name='Fixture GPU'; device='1234/5678'; driverModel='WDDM 3.2'; driverVersion='1'; driverSupport='Stable'; enabled=$true})}
Assert-Check 'HAGS baseline is explicit and can be saved without changing its observation' (
    (Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsNoBaseline')
Save-BarqHagsBaseline $hagsData $hagsSample
$hagsSample.savedOverride = 1
$hagsSample.overrideStatus = 'Recorded'
Assert-Check 'HAGS cannot confirm changes during the same boot' ((Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsSameBoot')
$hagsSample.bootTime = '90'
Assert-Check 'HAGS rejects a boot earlier than the baseline' ((Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsComparisonUnavailable')
$hagsSample.bootTime = '200'
$hagsSample.adapters[0].enabled = $false
Assert-Check 'HAGS detects a changed effective state after a different boot' ((Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsEffectiveChanged')
$hagsSample.adapters[0].enabled = $true
Assert-Check 'HAGS distinguishes matching effective state from a mismatched saved override' (
    (Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsOverrideDiffers')
$hagsSample.savedOverride = $null
$hagsSample.overrideStatus = 'Absent'
Assert-Check 'HAGS confirms both effective and saved state when they match' ((Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsMatchesBaseline')
$hagsSample.adapters[0].driverVersion = '2'
Assert-Check 'HAGS declines to compare across driver changes' ((Get-BarqHagsTracking $hagsData $hagsSample).status -ceq 'HagsEnvironmentChanged')
Save-BarqHagsBaseline $hagsData $hagsSample
Assert-Check 'Saving a replacement HAGS baseline archives the previous record' (
    @(Get-ChildItem (Join-Path $hagsData 'Hags') -Filter 'Baseline-*.json' -File).Count -eq 1)
$hagsTargetData = Join-Path $output 'HAGS test target'
Assert-Rejected 'HAGS refuses preparing a test of the already effective state' { Save-BarqHagsBaseline $hagsTargetData $hagsSample -Target On }
Save-BarqHagsBaseline $hagsTargetData $hagsSample -Target Off
$hagsTargeted = Get-BarqHagsTracking $hagsTargetData $hagsSample
Assert-Check 'HAGS saves an explicit opposing target without verifying it during the same boot' (
    $hagsTargeted.testTarget -ceq 'Off' -and $hagsTargeted.status -ceq 'HagsSameBoot' -and !$hagsTargeted.targetResult)
$hagsSample.bootTime = '300'
Assert-Check 'HAGS reports a target not reached after restart even if the baseline matches' (
    (Get-BarqHagsTracking $hagsTargetData $hagsSample).targetResult -ceq 'HagsTargetNotReached')
$hagsSample.adapters[0].enabled = $false
Assert-Check 'HAGS verifies the test target only from the reported effective state on a later boot' (
    (Get-BarqHagsTracking $hagsTargetData $hagsSample).targetResult -ceq 'HagsTargetReached')
$hagsSample.adapters[0].driverVersion = '3'
Assert-Check 'HAGS avoids verifying a test target after a driver change' (!(Get-BarqHagsTracking $hagsTargetData $hagsSample).targetResult)
$recoveries = Join-Path $output 'Full Tweak recovery fixture'
Import-Module (Join-Path $extract 'lib\Barq.Common.psm1') -Force
$pendingMode = [IO.Directory]::CreateDirectory((Join-Path $recoveries 'GameModeRecovery')).FullName
$archivedPower = [IO.Directory]::CreateDirectory((Join-Path $recoveries 'PowerPlanRecovery')).FullName
[IO.File]::WriteAllText((Join-Path $pendingMode 'Original.bin'),'Fixture only')
[IO.File]::WriteAllText((Join-Path $archivedPower 'Restored-fixture.bin'),'Archived fixture')
$followUp = @(Get-BarqFullTweakFollowUp $hagsData $recoveries)
Assert-Check 'Full Tweak follow-up distinguishes current recovery, archived records, and HAGS checking' (
    ($followUp.target -join ',') -ceq 'GameMode,Hags' -and
    ($followUp.label -join ',') -ceq 'FullTweakReviewRecovery,FullTweakCheckHags')
$colorControl = Join-Path $extract 'WindowsColors.ps1'
$colorModes = 'Dark','Light','Default','Unknown'
$colors = & $colorControl
Assert-Check 'Standard color inspection reports Windows and app modes separately' (
    !$colors.canApply -and $colors.windows -cin $colorModes -and $colors.apps -cin $colorModes)
Assert-Rejected 'Standard color mode Apply is blocked' { & $colorControl -Action Apply -Mode Dark -Expected '1/1' -Confirm:$false }
$explorerControl = Join-Path $extract 'ExplorerOptions.ps1'
$explorer = @(& $explorerControl)
Assert-Check 'Standard Explorer inspection reports independent visibility settings' (
    $explorer.Count -eq 2 -and $explorer[0].setting -ceq 'Extensions' -and $explorer[1].setting -ceq 'HiddenItems' -and
    !@($explorer | Where-Object canApply).Count)
Assert-Rejected 'Standard Explorer Apply is blocked' { & $explorerControl -Action Apply -Setting Extensions -Value Show -Expected Hide -Confirm:$false }
$taskbar = @(& $explorerControl -Area Taskbar)
Assert-Check 'Standard taskbar inspection reports alignment and Task View separately' (
    $taskbar.Count -eq 2 -and $taskbar[0].setting -ceq 'TaskbarAlignment' -and $taskbar[1].setting -ceq 'TaskView' -and
    !@($taskbar | Where-Object canApply).Count)
Assert-Rejected 'Standard taskbar Apply is blocked' { & $explorerControl -Action Apply -Setting TaskbarAlignment -Value Left -Expected Center -Confirm:$false }
Assert-Check 'WinGet catalog exposes exact IDs and the community source' (
    ($catalog.id -join ',') -ceq (@(
    '7zip.7zip'
    'Notepad++.Notepad++'
    'VideoLAN.VLC'
    'Google.Chrome'
    'Mozilla.Firefox'
    'Brave.Brave'
    'Valve.Steam'
    'EpicGames.EpicGamesLauncher'
    'Discord.Discord'
    'Microsoft.PowerToys'
    'Microsoft.VisualStudioCode'
    'Vivaldi.Vivaldi'
    'LibreWolf.LibreWolf'
    'Blizzard.BattleNet'
    'ElectronicArts.EADesktop'
    'GOG.Galaxy'
    'Ubisoft.Connect'
    'Nvidia.GeForceNow'
    'Playnite.Playnite'
    'CPUID.CPU-Z'
    'TechPowerUp.GPU-Z'
    'REALiX.HWiNFO'
    'CPUID.HWMonitor'
    'Guru3D.Afterburner'
    'CrystalDewWorld.CrystalDiskInfo'
    'CrystalDewWorld.CrystalDiskMark'
    'Maxon.CinebenchR23'
    'OBSProject.OBSStudio'
    'Audacity.Audacity'
    'BlenderFoundation.Blender'
    'HandBrake.HandBrake'
    'GIMP.GIMP.3'
    'dotPDN.PaintDotNet'
    'ShareX.ShareX'
    'AIMP.AIMP'
    'Telegram.TelegramDesktop'
    'OpenWhisperSystems.Signal'
    'Microsoft.Teams'
    'Zoom.Zoom'
    'SlackTechnologies.Slack'
    'TeamSpeakSystems.TeamSpeakClient'
    'Adobe.Acrobat.Reader.64-bit'
    'SumatraPDF.SumatraPDF'
    'TheDocumentFoundation.LibreOffice'
    'Obsidian.Obsidian'
    'Mozilla.Thunderbird'
    'Google.GoogleDrive'
    'Dropbox.Dropbox'
    'Microsoft.OneDrive'
    'RARLab.WinRAR'
    'voidtools.Everything'
    'RevoUninstaller.RevoUninstaller'
    'AntibodySoftware.WizTree'
    'Rufus.Rufus'
    'Bitwarden.Bitwarden'
    'LocalSend.LocalSend'
    'AnyDesk.AnyDesk'
    'TeamViewer.TeamViewer'
    'Git.Git'
    'GitHub.GitHubDesktop'
    'OpenJS.NodeJS.LTS'
    'Python.Python.3.14'
    'Microsoft.PowerShell'
    'Microsoft.WindowsTerminal'
    'Microsoft.DotNet.DesktopRuntime.8'
    'Microsoft.DotNet.DesktopRuntime.10'
    'Microsoft.VCRedist.2015+.x64'
    'Microsoft.VCRedist.2015+.x86'
    'ONLYOFFICE.DesktopEditors'
    'geeksoftwareGmbH.PDF24Creator'
    'Cyanfish.NAPS2'
    'tecwindow.Albayan'
    'Mostaqem.Mostaqem'
    'Rakuten.Viber'
    'Parsec.Parsec'
    'HeroicGamesLauncher.HeroicGamesLauncher'
    'Overwolf.CurseForge'
    'Roblox.Roblox'
    'MoonlightGameStreamingProject.Moonlight'
    'LizardByte.Sunshine'
    'CXWorld.CapFrameX'
    'Guru3D.RTSS'
    'Logitech.GHUB'
    'SteelSeries.GG'
    'Corsair.iCUE.5'
    'OpenRGB.OpenRGB'
    'Rem0o.FanControl'
    'Geeks3D.FurMark.2'
    'LibreHardwareMonitor.LibreHardwareMonitor'
    'Resplendence.LatencyMon'
    'Ookla.Speedtest.Desktop'
    'Wagnardsoft.DisplayDriverUninstaller'
    'TechPowerUp.NVCleanstall'
    'GlennDelahoy.SnappyDriverInstallerOrigin'
    'Intel.IntelDriverAndSupportAssistant'
    'lostindark.DriverStoreExplorer'
    'CodecGuide.K-LiteCodecPack.Standard'
    'DuongDieuPhap.ImageGlass'
    'ByteDance.CapCut'
    'KDE.Kdenlive'
    'Streamlabs.Streamlabs'
    'streamerbot.streamerbot'
    'Elgato.StreamDeck'
    'Elgato.WaveLink'
    'VB-Audio.Voicemeeter.Banana'
    'KeePassXCTeam.KeePassXC'
    'amir1376.ABDownloadManager'
    'DucFabulous.UltraViewer'
    'Ventoy.Ventoy'
    'RaspberryPiFoundation.RaspberryPiImager'
    'CGSecurity.TestDisk'
    'Piriform.Recuva'
    'Eassos.DiskGenius'
    'Hasleo.BackupSuiteFree'
    'Veeam.VeeamAgent'
    'WinDirStat.WinDirStat'
    'Klocman.BulkCrapUninstaller'
    'BleachBit.BleachBit'
    'RamenSoftware.Windhawk'
    'CharlesMilette.TranslucentTB'
    'StartIsBack.StartAllBack'
    'Famatech.AdvancedIPScanner'
    'WiresharkFoundation.Wireshark'
    'PuTTY.PuTTY'
    'WinSCP.WinSCP'
    'Tailscale.Tailscale'
    'Proton.ProtonVPN'
    'Malwarebytes.Malwarebytes'
    'Malwarebytes.AdwCleaner'
    'Emsisoft.EmergencyKit'
    'Microsoft.SafetyScanner'
    'Microsoft.Sysinternals.Autoruns'
    'Microsoft.Sysinternals.ProcessExplorer'
    'Henry++.simplewall'
    'Anthropic.Claude'
    'OpenAI.ChatGPT'
    'Ollama.Ollama'
    'ElementLabs.LMStudio'
    'Microsoft.VCRedist.2013.x64'
    'Microsoft.VCRedist.2013.x86'
    'Microsoft.VCRedist.2012.x64'
    'Microsoft.VCRedist.2012.x86'
    'Microsoft.VCRedist.2010.x64'
    'Microsoft.VCRedist.2010.x86'
    'Microsoft.DirectX'
    'Mojang.MinecraftLauncher'
    'PrismLauncher.PrismLauncher'
    'RiotGames.Valorant.EU'
    'PlayStation.PSRemotePlay'
    'PlayStation.PlayStationAccessories'
    'Google.PlayGames'
    'BlueStack.BlueStacks'
    'Libretro.RetroArch'
    'RazerInc.RazerInstaller.Synapse4'
    'Asus.ArmouryCrate'
    'seerge.g-helper'
    'OCBase.OCCT.Personal'
    'PrimateLabs.Geekbench.6'
    'Unigine.SuperpositionBenchmark'
    'AlexanderShaduri.GSmartControl'
    'xanderfrangos.twinkletray'
    'Spotify.Spotify'
    'MeldStudio.MeldStudio'
    'Elgato.CameraHub'
    'dev47apps.DroidCam'
    'KDE.Krita'
    'Inkscape.Inkscape'
    'Meltytech.Shotcut'
    'File-New-Project.EarTrumpet'
    'AntoineAflalo.SoundSwitch'
    'Flow-Launcher.Flow-Launcher'
    'Ditto.Ditto'
    'qBittorrent.qBittorrent'
    'M2Team.NanaZip'
    'CodeSector.TeraCopy'
    'QL-Win.QuickLook'
    'rocksdanister.LivelyWallpaper'
    'Rainmeter.Rainmeter'
    'Cloudflare.Warp'
    'Devolutions.UniGetUI'
    'Opera.OperaGX'
    'Zen-Team.Zen-Browser'
    'EclipseAdoptium.Temurin.21.JRE'
    'CreativeTechnology.OpenAL'
    'Gyan.FFmpeg'
    'yt-dlp.yt-dlp'
    'AutoHotkey.AutoHotkey'
    'Notion.Notion'
    'Mega.MEGASync'
) -join ',') -and
    !@($catalog | Where-Object { $_.source -cne 'winget' -or $_.category -cnotin 'AppUtilities','AppMedia','AppBrowsers','AppGaming','AppHardware','AppOffice','AppChat','AppDev','AppRepair','AppAi' }).Count)
Assert-Rejected 'WinGet install rejects IDs outside the catalog before calling WinGet' { & $wingetControl -Action Install -Id 'Other.App' }
Assert-Rejected 'WinGet uninstall rejects IDs outside the catalog before calling WinGet' { & $wingetControl -Action Uninstall -Id 'Other.App' }
Assert-Rejected 'WinGet batch rejects an entire list if any app is outside the catalog' { & $wingetControl -Action InstallBatch -BatchIds '7zip.7zip,Other.App' }
Assert-Rejected 'WinGet batch rejects duplicate app IDs' { & $wingetControl -Action InstallBatch -BatchIds '7zip.7zip,7zip.7zip' }
$savedApps = Join-Path $output 'One App.barq-apps.json'
& $wingetControl -Action SaveList -ListPath $savedApps -BatchIds 'Mozilla.Firefox'
$restoredApps = @(& $wingetControl -Action ReadList -ListPath $savedApps)
Assert-Check 'A single-app install list round-trips with its exact ID' ($restoredApps.Count -eq 1 -and $restoredApps[0].id -ceq 'Mozilla.Firefox')
Assert-Rejected 'Saving an install list rejects an existing filename' { & $wingetControl -Action SaveList -ListPath $savedApps -BatchIds 'Google.Chrome' }
Assert-Check 'A rejected save leaves the existing install list intact' ((& $wingetControl -Action ReadList -ListPath $savedApps).id -ceq 'Mozilla.Firefox')
$portable = Join-Path $extract 'PortableTools.ps1'
$tools = @(& $portable)
Assert-Check 'Portable tools catalog offers eight publisher entries with three verified launch modes' (
    $tools.Count -eq 8 -and @($tools | Where-Object mode -ne 'Page').Count -eq 3 -and
    !@($tools | Where-Object { ([uri]$_.url).Scheme -ne 'https' }).Count)
$missingTool = Join-Path $output 'Autoruns64.exe'
Assert-Check 'Portable tools reports an unavailable local copy' (
    (& $portable -Action Verify -Id Autoruns -Path $missingTool).status -ceq 'PortableMissing')
[IO.File]::WriteAllText($missingTool,'Invalid test fixture')
Assert-Check 'Portable tools refuses to start a modified file with the expected name' (
    (& $portable -Action Run -Id Autoruns -Path $missingTool).status -ceq 'PortableInvalid')
Assert-Rejected 'A publisher-page entry cannot launch an executable' { & $portable -Action Run -Id WizTree -Path $missingTool }
$obsFixture = [IO.Directory]::CreateDirectory((Join-Path $output 'OBS source'))
$obsInput = Join-Path $obsFixture.FullName 'basic.ini'
$obsProfile = Join-Path $extract 'ObsRecordingProfile.ps1'
$obsIni = @('[Output]','Mode=Simple','[SimpleOutput]','RecFormat=mkv','RecQuality=Small','RecEncoder=x264',
    'FilePath=X:\Private','StreamEncoder=nvenc','[Auth]','Token=fixture-only')
[IO.File]::WriteAllLines($obsInput,$obsIni)
[IO.File]::WriteAllText((Join-Path $obsFixture.FullName 'service.json'),'{"key":"fixture-only"}')
$obsInputHash = (Get-FileHash -LiteralPath $obsInput).Hash
$obsPreview = & $obsProfile -Source $obsInput
$prepared = & $obsProfile -Action Prepare -Source $obsInput -Expected $obsPreview.selection -DataRoot $output
$preparedFiles = @(Get-ChildItem -LiteralPath $prepared.path)
$preparedText = [IO.File]::ReadAllText($preparedFiles[0].FullName)
Assert-Check 'OBS import folder contains only projected recording settings and preserves the source' (
    $prepared.status -ceq 'ObsPrepared' -and $preparedFiles.Count -eq 1 -and $preparedFiles[0].Name -ceq 'basic.ini' -and
    (Split-Path $prepared.path -Leaf) -ceq $prepared.name -and $preparedText.Contains("Name=$($prepared.name)") -and
    $preparedText.Contains('RecFormat2=mkv') -and $preparedText -notmatch 'fixture-only|FilePath|StreamEncoder' -and
    (Get-FileHash -LiteralPath $obsInput).Hash -ceq $obsInputHash)
$anotherProfile = & $obsProfile -Action Prepare -Source $obsInput -Expected $obsPreview.selection -DataRoot $output
Assert-Check 'Preparing the same OBS source twice produces distinct import folders' ($prepared.path -cne $anotherProfile.path)
[IO.File]::WriteAllLines($obsInput,($obsIni -replace 'RecQuality=Small','RecQuality=HQ'))
Assert-Rejected 'OBS preparation rejects changed recording settings' {
    & $obsProfile -Action Prepare -Source $obsInput -Expected $obsPreview.selection -DataRoot $output
}
[IO.File]::WriteAllLines($obsInput,($obsIni -replace 'Mode=Simple','Mode=Advanced'))
Assert-Check 'OBS advanced output is outside the recording profile import scope' (
    (& $obsProfile -Source $obsInput).status -ceq 'ObsUnsupported')
$sceneWorker = Join-Path $extract 'ObsSceneCollection.ps1'
$sceneInput = Join-Path $obsFixture.FullName 'original.json'
$imagePath = Join-Path $obsFixture.FullName 'image.png'
$sceneExport = '{"name":"Sample","version":2,"DesktopAudioDevice1":{"settings":{"device_id":"fixture-only"}},"modules":{"token":"fixture-only"},"sources":[{"id":"scene","name":"Intro","settings":{"items":[{"name":"Image","visible":true,"pos":{"x":15,"y":20}}]}},{"id":"image_source","name":"Image","settings":{"file":"image.png"}}]}'
[IO.File]::WriteAllText($sceneInput,$sceneExport)
$missingScene = & $sceneWorker -Source $sceneInput
Assert-Check 'Scene preview reports missing media by source name' (
    $missingScene.status -ceq 'ObsSceneBlocked' -and $missingScene.issues[0].code -ceq 'ObsSceneMissing' -and
    $missingScene.issues[0].detail -ceq 'Image')
[IO.File]::WriteAllText($imagePath,'test media bytes')
$scenePreview = & $sceneWorker -Source $sceneInput
$sceneCopy = & $sceneWorker -Action Prepare -Source $sceneInput -Expected $scenePreview.selection -DataRoot $output
$sceneText = [IO.File]::ReadAllText($sceneCopy.path)
$sceneJson = ConvertFrom-Json $sceneText
$mediaCopy = $sceneJson.sources[1].settings.file
Assert-Check 'Scene prepare copies media durably, preserves placement and excludes global data' (
    $sceneCopy.status -ceq 'ObsScenePrepared' -and $sceneJson.name -ceq $sceneCopy.name -and
    $sceneJson.sources[0].settings.items[0].pos.x -eq 15 -and $sceneText -notmatch 'fixture-only' -and
    (Get-FileHash -LiteralPath $mediaCopy).Hash -ceq (Get-FileHash -LiteralPath $imagePath).Hash -and
    ![IO.Path]::GetFullPath($mediaCopy).StartsWith($extract,[StringComparison]::OrdinalIgnoreCase) -and
    [IO.File]::ReadAllText($sceneInput) -ceq $sceneExport)
[IO.File]::AppendAllText($imagePath,'changed')
Assert-Rejected 'Scene preparation refuses media changed since preview' {
    & $sceneWorker -Action Prepare -Source $sceneInput -Expected $scenePreview.selection -DataRoot $output
}
[IO.File]::WriteAllText($sceneInput,$sceneExport.Replace('image_source','browser_source'))
$pluginScene = & $sceneWorker -Source $sceneInput
Assert-Check 'Scene preview blocks browser and other unsupported sources' (
    $pluginScene.status -ceq 'ObsSceneBlocked' -and $pluginScene.issues[0].code -ceq 'ObsSceneSourceType')
$inspection = & (Join-Path $extract 'Inspect.ps1')
Assert-Check 'Independent Inspect runs from extracted folder' ($inspection.windowsBuild -gt 0)
$measure = Join-Path $extract 'Measure.ps1'
$beforeRun = & $measure -Action Before -DataRoot (Join-Path $output 'Before') -Conditions @{
    durationSeconds=10; epicEndpoint='Bahrain'; intendedTweak='XboxStartup'
}
Assert-Check 'Local Before exports without frame telemetry' (
    $beforeRun.visit.before.frames.status -eq 'NotRequested' -and [IO.File]::Exists($beforeRun.path))
Assert-Check 'Before exports only recognized Game Mode and Fortnite GPU preference states' (
    $beforeRun.visit.before.savedTweaks.gameMode -cin 'On','Off','Default','Unknown' -and
    $beforeRun.visit.before.savedTweaks.fortniteGpuPreference -cin 'WindowsDefault','PowerSaving','HighPerformance','NotFound','Ambiguous','Unknown')
$recording = & (Join-Path $extract 'BackgroundRecording.ps1') -Action Inspect
Assert-Check 'Before exports the same saved background recording preference as Inspect' (
    $beforeRun.visit.before.savedTweaks.backgroundRecording -cin 'On','Off','Unconfigured','Unknown' -and
    $beforeRun.visit.before.savedTweaks.backgroundRecording -ceq $recording.preference)
$xbox = & (Join-Path $extract 'XboxStartup.ps1') -Action Inspect
Assert-Check 'Before exports the Xbox startup state and app version from Inspect' (
    $beforeRun.visit.before.savedTweaks.xboxStartupState -ceq $xbox.state -and
    $beforeRun.visit.before.savedTweaks.xboxAppVersion -ceq $xbox.version)
$untouchedHash = (Get-FileHash -LiteralPath $beforeRun.path).Hash
$fixtureDirectory = [IO.Directory]::CreateDirectory((Join-Path $output 'After fixture'))
$fixtureVisit = Join-Path $fixtureDirectory.FullName 'Barq-Measure.json'
[IO.File]::Copy($beforeRun.path,$fixtureVisit)
$original = Read-BarqVisit $fixtureVisit
$originalBefore = $original.before | ConvertTo-Json -Depth 10 -Compress
$original | Add-Member -NotePropertyName rawPath -NotePropertyValue 'C:\Users\private\file.txt'
Assert-Rejected 'Unexpected report fields are rejected' { Write-BarqVisit $original $fixtureVisit -Replace }
$original = Read-BarqVisit $fixtureVisit
$original.before.savedTweaks.fortniteGpuPreference = 'C:\Private\Fortnite.exe'
Assert-Rejected 'A saved GPU preference cannot contain a local path' { Write-BarqVisit $original $fixtureVisit -Replace }
$original = Read-BarqVisit $fixtureVisit
Assert-Rejected 'Interrupted write before replacement raises failure' {
    Write-BarqVisit $original $fixtureVisit -Replace -BeforeCommit { throw 'Simulated interruption' }
}
Assert-Check 'Interrupted write preserves committed JSON and clears staging file' (
    (Get-FileHash -LiteralPath $fixtureVisit).Hash -eq $untouchedHash -and
    !@(Get-ChildItem -LiteralPath $fixtureDirectory.FullName -Filter '*.tmp').Count)
$afterRun = & $measure -Action After -VisitPath $fixtureVisit -DataRoot (Join-Path $output 'After') -Conditions @{durationSeconds=10; intendedTweak='PowerPlans'}
$comparison = & $measure -Action Compare -VisitPath $fixtureVisit
Assert-Check 'After updates same visit and keeps the original Before' (
    $comparison.visit.visitId -eq $original.visitId -and $null -ne $comparison.visit.after -and
    ($comparison.visit.before | ConvertTo-Json -Depth 10 -Compress) -eq $originalBefore -and
    (Get-FileHash -LiteralPath $beforeRun.path).Hash -eq $untouchedHash)
Assert-Check 'The intended setting survives the round trip and After uses the Before choice' (
    $comparison.visit.before.conditions.intendedTweak -ceq 'XboxStartup' -and
    $comparison.visit.after.conditions.intendedTweak -ceq 'XboxStartup')
Assert-Check 'Incompatible local captures report the changed endpoint without deltas' (
    $comparison.visit.comparison.status -eq 'Incompatible' -and
    'epicEndpoint' -in $comparison.visit.comparison.blockers -and $null -eq $comparison.visit.comparison.frameDeltas)
Assert-Rejected 'A duplicate After is rejected' { & $measure -Action After -VisitPath $fixtureVisit -Conditions @{durationSeconds=10} }

$matched = ConvertTo-BarqConditions @{
    scenario='PrivateCreative'; warmedUp=$true; matchedSetup=$true; durationSeconds=10; rendering='Performance'
    fpsCap=144; refreshHz=144; width=1920; height=1080; displayMode='Fullscreen'; vSync='Off'
    workload='GameOnly'; networkLink='Ethernet'; inputDevice='MouseKeyboard'
}
$a = [pscustomobject]@{conditions=$matched; inspect=$inspection; frames=$frames}
$b = [pscustomobject]@{conditions=$matched; inspect=$inspection; frames=$frames.Clone()}
$b.frames.p99Ms = 14
$difference = Compare-BarqCapture $a $b
Assert-Check 'Matched frames produce an observed delta with no gain claim' (
    $difference.status -eq 'ObservedDifference' -and $difference.frameDeltas.p99Ms -eq -2.667 -and $difference.gainStatus -eq 'NotEstablished')
$matched.PSObject.Properties.Remove('intendedTweak')
Assert-Check 'Older visit conditions without an intended setting still compare' (
    (Compare-BarqCapture $a $b).status -ceq 'ObservedDifference')
$matched | Add-Member -NotePropertyName intendedTweak -NotePropertyValue 'Unspecified'
$b.frames = @{status='AccessDenied'}
Assert-Check 'Matched conditions with missing ETW produce no delta' ((Compare-BarqCapture $a $b).status -eq 'TelemetryUnavailable')
$a | Add-Member savedTweaks @{gameMode='On'; fortniteGpuPreference='WindowsDefault'}
$b | Add-Member savedTweaks @{gameMode='On'; fortniteGpuPreference='HighPerformance'}
$b.frames = $frames.Clone()
$singleTweak = Compare-BarqCapture $a $b
Assert-Check 'A single observed Full Tweak change keeps the frame comparison available' (
    $singleTweak.status -ceq 'ObservedDifference' -and ($singleTweak.tweakChanges -join ',') -ceq 'fortniteGpuPreference')
$matched.intendedTweak = 'FortniteGraphics'
Assert-Check 'A change to the intended setting allows the matched frame comparison' (
    (Compare-BarqCapture $a $b).status -ceq 'ObservedDifference')
$matched.intendedTweak = 'GameMode'
$wrongTweak = Compare-BarqCapture $a $b
Assert-Check 'Changing a different setting does not satisfy the intent saved in Before' (
    'IntendedTweakUnchanged' -cin $wrongTweak.blockers -and $null -eq $wrongTweak.frameDeltas)
$matched.intendedTweak = 'Unspecified'
$b.savedTweaks.gameMode = 'Off'
$multiple = Compare-BarqCapture $a $b
Assert-Check 'Multiple observed Full Tweak changes block frame deltas' (
    $multiple.status -ceq 'Incompatible' -and $null -eq $multiple.frameDeltas -and
    'MultipleTweaksChanged' -cin $multiple.blockers -and ($multiple.tweakChanges -join ',') -ceq 'gameMode,fortniteGpuPreference')
$b.savedTweaks.fortniteGpuPreference = 'Unknown'
Assert-Check 'An unreadable preference is not treated as an observed change' (
    ((Compare-BarqCapture $a $b).tweakChanges -join ',') -ceq 'gameMode')
$matched.intendedTweak = 'FortniteGraphics'
$unknownTweak = Compare-BarqCapture $a $b
Assert-Check 'An unreadable intended setting withholds frame deltas' (
    'IntendedTweakUnavailable' -cin $unknownTweak.blockers -and $null -eq $unknownTweak.frameDeltas)
$matched.intendedTweak = 'Unspecified'
$b.inspect = $inspection | Select-Object *
$b.inspect.powerPlan = 'a1841308-3541-4fab-bc81-f71556f20b4a'
if ($a.inspect.powerPlan -eq $b.inspect.powerPlan) { $b.inspect.powerPlan = '381b4222-f694-41f0-9685-ff5bb260df2e' }
Assert-Check 'An observed plan change participates in the Full Tweak comparison' (
    ((Compare-BarqCapture $a $b).tweakChanges -join ',') -ceq 'gameMode,powerPlan')

$b.inspect = $inspection
$b.savedTweaks.gameMode = 'On'
$matched.intendedTweak = 'BackgroundRecording'
$b.savedTweaks.backgroundRecording = 'Off'
$missingRecording = Compare-BarqCapture $a $b
Assert-Check 'Captures lacking a saved recording preference cannot verify the intended change' (
    'IntendedTweakUnavailable' -cin $missingRecording.blockers -and !$missingRecording.tweakChanges.Count)
$a.savedTweaks.backgroundRecording = 'On'
$recordingChange = Compare-BarqCapture $a $b
Assert-Check 'A single intended recording preference change permits frame deltas' (
    $recordingChange.status -ceq 'ObservedDifference' -and ($recordingChange.tweakChanges -join ',') -ceq 'backgroundRecording')
$b.savedTweaks.gameMode = 'Off'
$recordingAndMode = Compare-BarqCapture $a $b
Assert-Check 'Recording and Game Mode changes together withhold frame deltas' (
    'MultipleTweaksChanged' -cin $recordingAndMode.blockers -and $null -eq $recordingAndMode.frameDeltas)

$b.savedTweaks.gameMode = 'On'
$b.savedTweaks.backgroundRecording = 'On'
$matched.intendedTweak = 'XboxStartup'
$a.savedTweaks.xboxStartupState = 'XboxStartupOn'
$b.savedTweaks.xboxStartupState = 'XboxStartupOffByUser'
$a.savedTweaks.xboxAppVersion = '1.2.3.0'
$b.savedTweaks.xboxAppVersion = '1.2.4.0'
$updatedXbox = Compare-BarqCapture $a $b
Assert-Check 'A different Xbox app version prevents the Xbox startup comparison' (
    'XboxAppVersionChanged' -cin $updatedXbox.blockers -and $null -eq $updatedXbox.frameDeltas)
$b.savedTweaks.xboxAppVersion = $a.savedTweaks.xboxAppVersion
$changedXbox = Compare-BarqCapture $a $b
Assert-Check 'A saved Xbox startup change on the same app version permits frame deltas' (
    $changedXbox.status -ceq 'ObservedDifference' -and ($changedXbox.tweakChanges -join ',') -ceq 'xboxStartupState')
$b.savedTweaks.xboxStartupState = 'XboxStartupUnconfigured'
$unconfiguredXbox = Compare-BarqCapture $a $b
Assert-Check 'An unconfigured Xbox startup state cannot establish the intended change' (
    'IntendedTweakUnavailable' -cin $unconfiguredXbox.blockers -and !$unconfiguredXbox.tweakChanges.Count)

$matched.intendedTweak = 'Hags'
$hagsSample.bootTime = '100'
$hagsSample.adapters[0].enabled = $true
$hagsBefore = Get-BarqHagsMeasureEvidence $hagsSample $original.visitId
$otherVisitHags = Get-BarqHagsMeasureEvidence $hagsSample ([guid]::NewGuid().ToString())
Assert-Check 'HAGS evidence reports the effective state and uses a visit-specific context' (
    $hagsBefore.hagsState -ceq 'On' -and $hagsBefore.hagsContext -cne $otherVisitHags.hagsContext -and
    ($hagsBefore.Keys | Sort-Object) -join ',' -ceq 'hagsBoot,hagsContext,hagsState')
$a.savedTweaks = $hagsBefore
$hagsSample.adapters[0].enabled = $false
$b.savedTweaks = Get-BarqHagsMeasureEvidence $hagsSample $original.visitId
$sameBootHags = Compare-BarqCapture $a $b
Assert-Check 'HAGS comparison requires a restart even when effective observations differ' (
    'HagsSameBoot' -cin $sameBootHags.blockers -and $null -eq $sameBootHags.frameDeltas)
$hagsSample.bootTime = '200'
$b.savedTweaks = Get-BarqHagsMeasureEvidence $hagsSample $original.visitId
$changedHags = Compare-BarqCapture $a $b
Assert-Check 'Effective HAGS change on the same graphics environment after restart permits a delta' (
    $changedHags.status -ceq 'ObservedDifference' -and ($changedHags.tweakChanges -join ',') -ceq 'hagsState')
$originalDriver = $hagsSample.adapters[0].driverVersion
$hagsSample.adapters[0].driverVersion = 'Unmatched'
$b.savedTweaks = Get-BarqHagsMeasureEvidence $hagsSample $original.visitId
Assert-Check 'HAGS comparison rejects driver drift' ('HagsEnvironmentChanged' -cin (Compare-BarqCapture $a $b).blockers)
$hagsSample.adapters[0].driverVersion = $originalDriver
$hagsSample.adapters[0].enabled = $null
Assert-Check 'Unreadable HAGS observation does not produce effective evidence' (
    $null -eq (Get-BarqHagsMeasureEvidence $hagsSample $original.visitId))

$normalEntry = Join-Path $extract 'Start-Barq.ps1'
$normalState = Join-Path $output 'Normal UI state'
$shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$launch = [Diagnostics.ProcessStartInfo]::new($shell)
$launch.Arguments = '-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "{0}" -DataRoot "{1}"' -f $normalEntry,$normalState
$launch.WorkingDirectory = $extract
$launch.CreateNoWindow = $true
$launch.UseShellExecute = $false
$normalUi = [Diagnostics.Process]::Start($launch)
try {
    $opened = $false
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while (!$normalUi.HasExited -and $watch.Elapsed.TotalSeconds -lt 20) {
        $normalUi.Refresh()
        if ($normalUi.MainWindowHandle -ne [IntPtr]::Zero -and $normalUi.MainWindowTitle -ceq $locales[0].Title) {
            $opened = $true
            break
        }
        Start-Sleep -Milliseconds 200
    }
    Assert-Check 'The standard UI opens and closes without a smoke harness' (
        $opened -and $normalUi.CloseMainWindow() -and $normalUi.WaitForExit(10000) -and $normalUi.ExitCode -eq 0)
} finally {
    if (!$normalUi.HasExited) { $normalUi.Kill(); $null = $normalUi.WaitForExit(5000) }
    $normalUi.Dispose()
}

$smokeExtract = Join-Path $output 'Extracted Barq WPF Verification'
Expand-Archive -LiteralPath $bundle.FullName -DestinationPath $smokeExtract
$smokeLab = [IO.Directory]::CreateDirectory((Join-Path $smokeExtract 'lab')).FullName
$smokeFile = Join-Path $PSScriptRoot 'lab\Barq.WindowSmoke.ps1'
[IO.File]::Copy($smokeFile,(Join-Path $smokeLab 'Barq.WindowSmoke.ps1'))
$uiPath = Join-Path $smokeExtract 'Start-Barq.cmd'
$uiOutput = Join-Path $output 'WPF'
$uiState = Join-Path $output 'UI state'
& $uiPath -DataRoot $uiState -SmokeDirectory $uiOutput -SmokeVisit $fixtureVisit
Assert-Check 'Packaged launcher captures Before, opens a visit, checks maintenance and app views, and persists Arabic' (
    $LASTEXITCODE -eq 0 -and [IO.File]::Exists((Join-Path $uiOutput 'en.png')) -and
    [IO.File]::Exists((Join-Path $uiOutput 'ar.png')) -and [IO.File]::ReadAllText((Join-Path $uiState 'language.txt')) -ceq 'ar')
$compactScreens = @(Get-ChildItem -LiteralPath $uiOutput -Filter '*-compact-*.png' -File)
Assert-Check 'All six tabs fit at minimum window size in English and Arabic' ($compactScreens.Count -eq 12)
Assert-Check 'Representative power, Game Bar, HAGS, Search and Defender settings unchanged' ($settings -eq (Get-SettingsSnapshot))
Write-Host "$script:passed checks passed."
Write-Host "Before report: $($beforeRun.path)"

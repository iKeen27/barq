#requires -Version 5.1
[CmdletBinding()]
param([switch]$LiveReadChecks)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$root = Join-Path $PSScriptRoot ('.verification\full-tweak-release-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($root)
$windowsPowerShell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'

function Invoke-Verification([string]$ScriptPath,[string]$LogPath,[string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments *> $LogPath
    if ($LASTEXITCODE -ne 0) {
        Get-Content -LiteralPath $LogPath -Tail 16 | Write-Host
        throw "Verification failed. See $LogPath"
    }
}

function Get-DiagnosticPair([string]$Setting) {
    $conditions = @{scenario='Diagnostics'; durationSeconds=10; intendedTweak=$Setting}
    $before = & $measure -Action Before -Conditions $conditions -DataRoot $root
    $after = & $measure -Action After -Conditions $conditions -VisitPath $before.path -DataRoot $root
    & $measure -Action Compare -VisitPath $after.path
}

$regressionLog = Join-Path $root 'Regression.log'
Write-Host 'Building the candidate and running the portable regression suite.'
Invoke-Verification (Join-Path $PSScriptRoot 'Verify-Barq.ps1') $regressionLog @('-OutputDirectory',$root)
$archive = Join-Path $root 'Barq-Measure.zip'
$extract = Join-Path $root 'Extracted Barq Measure'

$fixtures = [IO.Directory]::CreateDirectory((Join-Path $extract 'Fixtures')).FullName
$fixtureSource = Join-Path $PSScriptRoot 'lab\full-tweak-fixtures'
$recovery = [ordered]@{}
foreach ($name in 'Verify-StandardGameMode','Verify-StandardPowerPlan','Verify-FortniteGraphicsRecovery',
    'Verify-BackgroundRecordingRecovery','Verify-XboxStartupRecovery','Verify-GamingSettingsRecovery','Verify-EthernetHandoff',
    'Verify-EthernetLocalRecovery','Verify-WingetReadiness','Verify-WingetRunRecovery','Verify-CleanupHelperExport',
    'Verify-CustomerCleanupSelection','Verify-XboxServices','Verify-VisitReceipt','Verify-ObsSceneDiskBudget') {
    Write-Host "Running $name against the extracted candidate."
    $file = "$name.ps1"
    $scriptPath = Join-Path $fixtures $file
    $logPath = Join-Path $root "$name.log"
    Copy-Item -LiteralPath (Join-Path $fixtureSource $file) -Destination $scriptPath
    Invoke-Verification $scriptPath $logPath @()
    $recovery[$name] = $logPath
}

$xboxLabFixture = 'Verify-XboxAccessoryServiceRecovery'
$xboxLabLog = Join-Path $root "$xboxLabFixture.log"
Write-Host 'Checking Xbox lab recovery with simulated service transitions.'
Invoke-Verification (Join-Path $PSScriptRoot "lab\$xboxLabFixture.ps1") $xboxLabLog @('-OutputDirectory',$root)
$recovery[$xboxLabFixture] = $xboxLabLog

$explorerLabFixture = 'Verify-ExplorerExtensionsScope'
$explorerLabLog = Join-Path $root "$explorerLabFixture.log"
Write-Host 'Checking the File Explorer lab scope with simulated Windows configurations.'
Invoke-Verification (Join-Path $PSScriptRoot "lab\$explorerLabFixture.ps1") $explorerLabLog @()
$recovery[$explorerLabFixture] = $explorerLabLog

$live = $null
if ($LiveReadChecks) {
    $measure = Join-Path $extract 'Measure.ps1'
    Write-Host 'Checking actual saved settings through paired Windows diagnostics.'
    $xbox = Get-DiagnosticPair 'XboxStartup'
    $first = $xbox.visit.before.savedTweaks
    $second = $xbox.visit.after.savedTweaks
    foreach ($name in 'gameMode','fortniteGpuPreference','backgroundRecording','xboxStartupState','xboxAppVersion') {
        if ($first.PSObject.Properties[$name].Value -cne $second.PSObject.Properties[$name].Value) {
            throw "Saved setting changed during the read-only qualification: $name."
        }
    }
    $powerPlan = $xbox.visit.before.inspect.powerPlan
    if (!$powerPlan -or $powerPlan -ine $xbox.visit.after.inspect.powerPlan) {
        throw 'Expected a stable active Windows power plan during the read-only qualification.'
    }
    $xboxReason = if ($first.xboxAppVersion -and $first.xboxStartupState -cin
        'XboxStartupOff','XboxStartupOffByUser','XboxStartupOn','XboxStartupOffByPolicy','XboxStartupOnByPolicy') {
        'IntendedTweakUnchanged'
    } else { 'IntendedTweakUnavailable' }
    if ($xboxReason -cnotin $xbox.visit.comparison.blockers -or $null -ne $xbox.visit.comparison.frameDeltas) {
        throw 'The Xbox comparison did not report the expected result for unchanged settings.'
    }

    Write-Host 'Checking actual HAGS evidence from two captures on the same boot.'
    $hags = Get-DiagnosticPair 'Hags'
    $before = $hags.visit.before.savedTweaks
    $after = $hags.visit.after.savedTweaks
    $hagsReason = if ($before.hagsState -cnotin 'On','Off' -or $after.hagsState -cnotin 'On','Off') {
        'IntendedTweakUnavailable'
    } else { 'HagsSameBoot' }
    if ($hagsReason -cnotin $hags.visit.comparison.blockers -or $null -ne $hags.visit.comparison.frameDeltas) {
        throw 'The HAGS comparison did not report the expected result for captures without a restart.'
    }
    $live = [ordered]@{
        xboxReport=$xbox.path; xboxComparison=$xboxReason
        hagsReport=$hags.path; hagsComparison=$hagsReason
    }
}

$os = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$summary = [ordered]@{
    status='Passed'
    package=$archive
    packageSha256=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    regressionLog=$regressionLog
    uiScreenshots=(Join-Path $root 'WPF')
    recoveryLogs=$recovery
    liveReadChecks=$live
    targetWindows=@('24H2 x64','25H2 x64')
    qualificationHost=[ordered]@{displayVersion=$os.DisplayVersion; build="$($os.CurrentBuild).$($os.UBR)"; architecture=$env:PROCESSOR_ARCHITECTURE}
    automatedScope='Packaged regression, bilingual WPF smoke, isolated recovery and handoff fixtures, and simulated Xbox lab recovery.'
    withheldDirectWrites=@('Remote or ambiguous-route Ethernet driver settings','Win32PrioritySeparation','GlobalTimerResolutionRequests','SysMain startup configuration','USB Selective Suspend','HVCI/VBS','GPU/NIC MSI mode','Xbox service controls and File Explorer option changes in the standard package')
    realDeviceChecks='Physical NIC, GPU, remote-session, SysMain runtime, Xbox controller behavior with XboxGipSvc, live File Explorer extension visibility, AC and battery display idle timeout behavior, effective MPO state after restart and Fortnite gameplay require separate evidence.'
}
$summaryPath = Join-Path $root 'Qualification.json'
[IO.File]::WriteAllText($summaryPath,($summary | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
Write-Host "Qualification passed. Evidence at $summaryPath"

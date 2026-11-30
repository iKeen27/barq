#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Common.psm1')

$script:ConditionChoices = @{
    scenario=@('Diagnostics','PrivateCreative'); rendering=@('Unknown','Performance','DirectX11','DirectX12')
    displayMode=@('Unknown','Fullscreen','WindowedFullscreen','Windowed')
    vSync=@('Unknown','Off','On'); workload=@('Unknown','GameOnly','OBSRecording','OBSStreaming','OBSandLIVEStudio')
    networkLink=@('Unknown','Ethernet','WiFi'); inputDevice=@('Unknown','MouseKeyboard','ControllerWired','ControllerWireless')
    epicEndpoint=@('Off','Bahrain','Mumbai','Virginia','Germany','Tokyo','Sydney','SaoPaulo')
    intendedTweak=@('Unspecified','GameMode','FortniteGraphics','PowerPlans','BackgroundRecording','XboxStartup','Hags')
}
$script:XboxStartupStates = 'XboxStartupOff','XboxStartupOffByUser','XboxStartupOn','XboxStartupOffByPolicy','XboxStartupOnByPolicy'
$script:ConditionRanges = @{
    durationSeconds=@(10,120); fpsCap=@(-1,1000); refreshHz=@(0,1000)
    width=@(0,16384); height=@(0,16384)
}
$script:EvidenceRanges = @{
    gamePingMs=@(0,10000); gameUploadLossPct=@(0,100); gameDownloadLossPct=@(0,100)
    obsRenderingMissed=@(0,1000000); obsRenderingTotal=@(1,1000000)
    obsEncodingSkipped=@(0,1000000); obsEncodingTotal=@(1,1000000)
    controllerReportRateHz=@(1,16000); buttonToPcMs=@(0.01,10000); instrumentedPcMs=@(0.01,10000)
    physicalInputToScreenMs=@(0.01,10000); gpuTemperatureC=@(-50,150)
}

function ConvertTo-BarqNumber($Value, [double]$Minimum, [double]$Maximum, [switch]$Whole) {
    $number = 0.0
    if ($null -eq $Value -or $Value -is [bool] -or
        ![double]::TryParse([string]$Value,[Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture,[ref]$number) -or
        [double]::IsNaN($number) -or $number -lt $Minimum -or $number -gt $Maximum -or
        ($Whole -and $number -ne [Math]::Floor($number))) { throw 'Invalid numeric value.' }
    if ($Whole) { return [int]$number }
    return [Math]::Round($number, 3)
}

function ConvertTo-BarqConditions($InputObject) {
    $defaults = @{scenario='Diagnostics'; rendering='Unknown'; displayMode='Unknown'; vSync='Unknown'
        workload='Unknown'; networkLink='Unknown'; inputDevice='Unknown'; epicEndpoint='Off'; intendedTweak='Unspecified'
        durationSeconds=30; fpsCap=-1; refreshHz=0; width=0; height=0
        warmedUp=$false; matchedSetup=$false}
    foreach ($key in $script:ConditionChoices.Keys) {
        $value = Get-BarqProperty $InputObject $key
        if ($null -eq $value) { continue }
        if ($value -cnotin $script:ConditionChoices[$key]) { throw "Invalid condition: $key." }
        $defaults[$key] = [string]$value
    }
    foreach ($key in $script:ConditionRanges.Keys) {
        $value = Get-BarqProperty $InputObject $key
        if ($null -ne $value -and ($value -isnot [string] -or $value.Trim())) {
            $range = $script:ConditionRanges[$key]
            $defaults[$key] = ConvertTo-BarqNumber $value $range[0] $range[1] -Whole:($key -ne 'refreshHz')
        }
    }
    foreach ($key in 'warmedUp','matchedSetup') {
        $value = Get-BarqProperty $InputObject $key
        if ($null -eq $value) { continue }
        if ($value -isnot [bool]) { throw "Invalid confirmation: $key." }
        $defaults[$key] = $value
    }
    if ($defaults.scenario -eq 'PrivateCreative' -and !$defaults.warmedUp) {
        throw 'Confirm a warmed-up Private Creative session before starting.'
    }
    [pscustomobject]$defaults
}

function Read-BarqJsonInput([string]$Path) {
    if ([IO.FileInfo]::new($Path).Length -gt 262144) { throw 'Input file exceeds 256 KiB.' }
    $parameters = @{ErrorAction='Stop'}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $parameters.DateKind = 'String' }
    [IO.File]::ReadAllText($Path) | ConvertFrom-Json @parameters
}

function ConvertTo-BarqEvidence($InputObject) {
    $clean = @{}
    foreach ($key in $script:EvidenceRanges.Keys) {
        $value = Get-BarqProperty $InputObject $key
        if ($null -eq $value) { continue }
        $range = $script:EvidenceRanges[$key]
        $clean[$key] = ConvertTo-BarqNumber $value $range[0] $range[1] -Whole:($key -like 'obs*')
    }
    $method = Get-BarqProperty $InputObject 'physicalMethod'
    if ($clean.ContainsKey('physicalInputToScreenMs')) {
        if ($method -cnotin 'OpticalInstrument','VerifiedHighSpeedFootageEstimate') { throw 'Select a supported physical measurement method.' }
        $clean.physicalMethod = $method
        if ($method -eq 'VerifiedHighSpeedFootageEstimate') {
            $clean.cameraFps = ConvertTo-BarqNumber (Get-BarqProperty $InputObject 'cameraFps') 120 100000 -Whole
            $clean.cameraFrameIntervals = ConvertTo-BarqNumber (Get-BarqProperty $InputObject 'cameraFrameIntervals') 1 100000 -Whole
            $derived = 1000 * $clean.cameraFrameIntervals / $clean.cameraFps
            if ([Math]::Abs($derived-$clean.physicalInputToScreenMs) -gt 0.05) { throw 'Footage estimate does not match the frame count and camera FPS.' }
        }
    }
    foreach ($kind in 'Rendering','Encoding') {
        $count = if ($kind -eq 'Rendering') {'obsRenderingMissed'} else {'obsEncodingSkipped'}
        $total = "obs${kind}Total"
        if ($clean.ContainsKey($count) -ne $clean.ContainsKey($total) -or
            ($clean.ContainsKey($count) -and $clean[$count] -gt $clean[$total])) {
            throw "Enter valid paired OBS $kind counts."
        }
    }
    $netStatus = if (@($clean.Keys -like 'game*').Count) {'OperatorReported'} else {'Unavailable'}
    $obsStatus = if (@($clean.Keys -like 'obs*').Count) {'OperatorReported'} else {'Unavailable'}
    $sensorStatus = if ($clean.ContainsKey('gpuTemperatureC')) {'OperatorReported'} else {'Unavailable'}
    @{
        gameNet=@{status=$netStatus; pingMs=$clean['gamePingMs']; uploadLossPct=$clean['gameUploadLossPct']; downloadLossPct=$clean['gameDownloadLossPct']}
        obs=@{status=$obsStatus
            rendering=@{missedFrames=$clean['obsRenderingMissed']; totalFrames=$clean['obsRenderingTotal']}
            encoding=@{skippedFrames=$clean['obsEncodingSkipped']; totalFrames=$clean['obsEncodingTotal']}}
        responsiveness=@{
            controllerReportRateHz=$clean['controllerReportRateHz']; buttonToPcMs=$clean['buttonToPcMs']
            instrumentedPcMs=$clean['instrumentedPcMs']; physicalInputToScreenMs=$clean['physicalInputToScreenMs']
            physicalMethod=$clean['physicalMethod']; cameraFps=$clean['cameraFps']; cameraFrameIntervals=$clean['cameraFrameIntervals']
            source=$(if (@($clean.Keys | Where-Object {$_ -in 'controllerReportRateHz','buttonToPcMs','instrumentedPcMs','physicalInputToScreenMs'}).Count) {'OperatorReported'} else {'Unavailable'})
        }
        sensors=@{status=$sensorStatus; gpuTemperatureC=$clean['gpuTemperatureC']}
    }
}

function Get-BarqSummary($Capture) {
    $topic = 'InsufficientEvidence'
    $next = 'CapturePrivateCreative'
    $frames = $Capture.frames
    $gateway = $Capture.gateway
    $epic = $Capture.epic
    $obs = $Capture.evidence.obs
    if ($gateway.status -eq 'Observed' -and $gateway.sent -ge 10 -and $gateway.lossPct -gt 0) {
        $topic = 'GatewayLoss'; $next = 'RepeatGatewayUnderSameLoad'
    } elseif ($frames.status -eq 'Observed' -and $frames.spikeCount -gt 0) {
        $topic = 'FrameSpikes'; $next = 'RepeatCreativeRoute'
    } elseif ($obs.rendering.missedFrames -gt 0) {
        $topic = 'ObsRendering'; $next = 'RepeatWithObsStats'
    } elseif ($obs.encoding.skippedFrames -gt 0) {
        $topic = 'ObsEncoding'; $next = 'RepeatWithObsStats'
    } elseif ($epic.status -eq 'Observed' -and $epic.sent -ge 10 -and $epic.lossPct -gt 0) {
        $topic = 'EpicLoss'; $next = 'CheckInGameNetStats'
    } elseif ($frames.status -eq 'Observed') {
        $topic = 'NoTriggerObserved'; $next = 'RepeatCreativeRoute'
    }
    @{causeStatus='CauseUnconfirmed'; priority=$topic; nextTest=$next}
}

function Compare-BarqCapture($Before, $After) {
    if ($null -eq $After) { return @{status='BeforeOnly'; blockers=@(); frameDeltas=$null; gainStatus='NotEstablished'} }
    $conditions = $Before.conditions
    $blockers = @(foreach ($name in 'scenario','durationSeconds','rendering','fpsCap','refreshHz','width','height',
        'displayMode','vSync','workload','networkLink','inputDevice','epicEndpoint','warmedUp') {
        if ((Get-BarqProperty $conditions $name) -ne (Get-BarqProperty $After.conditions $name)) { $name }
    })
    if ($conditions.scenario -ne 'PrivateCreative') { $blockers += 'CompetitiveScenarioRequired' }
    if ($conditions.rendering -eq 'Unknown' -or $conditions.fpsCap -lt 0 -or !$conditions.refreshHz -or
        !$conditions.width -or !$conditions.height -or $conditions.displayMode -eq 'Unknown' -or
        $conditions.vSync -eq 'Unknown' -or $conditions.workload -eq 'Unknown' -or
        $conditions.inputDevice -eq 'Unknown' -or $conditions.networkLink -eq 'Unknown') { $blockers += 'IncompleteConditions' }
    if (!$After.conditions.matchedSetup) { $blockers += 'MatchNotConfirmed' }
    if ($Before.inspect.windowsBuild -ne $After.inspect.windowsBuild -or
        $Before.inspect.windowsRevision -ne $After.inspect.windowsRevision -or
        $Before.inspect.architecture -ne $After.inspect.architecture) { $blockers += 'WindowsChanged' }
    if ($Before.inspect.powerSource -ne $After.inspect.powerSource) { $blockers += 'PowerSourceChanged' }
    $beforeTweaks = Get-BarqProperty $Before 'savedTweaks'
    $afterTweaks = Get-BarqProperty $After 'savedTweaks'
    $beforeMode = Get-BarqProperty $beforeTweaks 'gameMode'
    $afterMode = Get-BarqProperty $afterTweaks 'gameMode'
    $beforeGpu = Get-BarqProperty $beforeTweaks 'fortniteGpuPreference'
    $afterGpu = Get-BarqProperty $afterTweaks 'fortniteGpuPreference'
    $beforeRecording = Get-BarqProperty $beforeTweaks 'backgroundRecording'
    $afterRecording = Get-BarqProperty $afterTweaks 'backgroundRecording'
    $beforePlan = Get-BarqProperty $Before.inspect 'powerPlan'
    $afterPlan = Get-BarqProperty $After.inspect 'powerPlan'
    $modeStates = 'On','Off','Default'
    $gpuStates = 'WindowsDefault','PowerSaving','HighPerformance'
    $recordingStates = 'On','Off','Unconfigured'
    $changes = @()
    $observed = @()
    if ($beforeMode -cin $modeStates -and $afterMode -cin $modeStates) {
        $observed += 'gameMode'
        if ($beforeMode -cne $afterMode) { $changes += 'gameMode' }
    }
    if ($beforeGpu -cin $gpuStates -and $afterGpu -cin $gpuStates) {
        $observed += 'fortniteGpuPreference'
        if ($beforeGpu -cne $afterGpu) { $changes += 'fortniteGpuPreference' }
    }
    if ($beforePlan -and $afterPlan) {
        $observed += 'powerPlan'
        if ($beforePlan -ine $afterPlan) { $changes += 'powerPlan' }
    }
    if ($beforeRecording -cin $recordingStates -and $afterRecording -cin $recordingStates) {
        $observed += 'backgroundRecording'
        if ($beforeRecording -cne $afterRecording) { $changes += 'backgroundRecording' }
    }
    $beforeXboxVersion = Get-BarqProperty $beforeTweaks 'xboxAppVersion'
    $afterXboxVersion = Get-BarqProperty $afterTweaks 'xboxAppVersion'
    $xboxVersionChanged = $beforeXboxVersion -and $afterXboxVersion -and $beforeXboxVersion -cne $afterXboxVersion
    $beforeXbox = Get-BarqProperty $beforeTweaks 'xboxStartupState'
    $afterXbox = Get-BarqProperty $afterTweaks 'xboxStartupState'
    if ($beforeXboxVersion -and $afterXboxVersion -and !$xboxVersionChanged -and
        $beforeXbox -cin $script:XboxStartupStates -and $afterXbox -cin $script:XboxStartupStates) {
        $observed += 'xboxStartupState'
        if ($beforeXbox -cne $afterXbox) { $changes += 'xboxStartupState' }
    }
    $intendedTweak = Get-BarqProperty $conditions 'intendedTweak'
    if ($intendedTweak -ceq 'Hags') {
        $beforeState = Get-BarqProperty $beforeTweaks 'hagsState'
        $afterState = Get-BarqProperty $afterTweaks 'hagsState'
        $beforeContext = Get-BarqProperty $beforeTweaks 'hagsContext'
        $afterContext = Get-BarqProperty $afterTweaks 'hagsContext'
        $beforeBoot = 0L
        $afterBoot = 0L
        if ($beforeState -cnotin 'On','Off' -or $afterState -cnotin 'On','Off' -or !$beforeContext -or !$afterContext -or
            ![long]::TryParse((Get-BarqProperty $beforeTweaks 'hagsBoot'),[ref]$beforeBoot) -or
            ![long]::TryParse((Get-BarqProperty $afterTweaks 'hagsBoot'),[ref]$afterBoot) -or $afterBoot -lt $beforeBoot) {
            $blockers += 'IntendedTweakUnavailable'
        } elseif ($beforeContext -cne $afterContext) {
            $blockers += 'HagsEnvironmentChanged'
        } elseif ($beforeBoot -eq $afterBoot) {
            $blockers += 'HagsSameBoot'
        } elseif ($beforeState -ceq $afterState) {
            $blockers += 'IntendedTweakUnchanged'
        } else { $changes += 'hagsState' }
    }
    if ($changes.Count -gt 1) { $blockers += 'MultipleTweaksChanged' }
    $target = switch -CaseSensitive ($intendedTweak) {
        'GameMode' { 'gameMode' }
        'FortniteGraphics' { 'fortniteGpuPreference' }
        'PowerPlans' { 'powerPlan' }
        'BackgroundRecording' { 'backgroundRecording' }
        'XboxStartup' { 'xboxStartupState' }
    }
    if ($target -and $target -cnotin $changes) {
        if ($target -cin $observed) { $blockers += 'IntendedTweakUnchanged' }
        elseif ($target -ceq 'xboxStartupState' -and $xboxVersionChanged) { $blockers += 'XboxAppVersionChanged' }
        else { $blockers += 'IntendedTweakUnavailable' }
    }
    $deltas = $null
    $status = 'Incompatible'
    if (!$blockers.Count) {
        $status = 'TelemetryUnavailable'
        if ($Before.frames.status -eq 'Observed' -and $After.frames.status -eq 'Observed') {
            $status = 'ObservedDifference'
            $deltas = @{}
            foreach ($name in 'p50Ms','p95Ms','p99Ms','maxMs','spikeCount') {
                $deltas[$name] = [Math]::Round((Get-BarqProperty $After.frames $name)-(Get-BarqProperty $Before.frames $name),3)
            }
        }
    }
    @{status=$status; blockers=$blockers; frameDeltas=$deltas; gainStatus='NotEstablished'; tweakChanges=$changes}
}

function Assert-BarqShareable($Value) {
    # Every exported string is a stable schema token, a build/version value, a timestamp or a GUID.
    $keys = ('schemaVersion kind visitId before after comparison capturedUtc conditions inspect frames boot processes ' +
        'gateway epic evidence summary status blockers frameDeltas gainStatus scenario rendering displayMode ' +
        'vSync workload networkLink inputDevice epicEndpoint durationSeconds fpsCap refreshHz width height warmedUp ' +
        'matchedSetup windowsBuild windowsRevision edition architecture logicalProcessors powerPlanStatus powerPlan ' +
        'powerSource source version sampleCount coverageSeconds p50Ms p95Ms p99Ms maxMs spikeThresholdMs spikeCount ' +
        'spikes offsetSeconds frameMs totalMs mainPathMs postBootMs ageHours role samples peakWorkingSetMiB ' +
        'meanCpuPct sent replies errors lossPct gameNet obs responsiveness sensors pingMs uploadLossPct downloadLossPct ' +
        'encoding missedFrames skippedFrames totalFrames controllerReportRateHz buttonToPcMs instrumentedPcMs ' +
        'physicalInputToScreenMs physicalMethod cameraFps cameraFrameIntervals gpuTemperatureC causeStatus priority nextTest ' +
        'savedTweaks gameMode fortniteGpuPreference backgroundRecording xboxStartupState xboxAppVersion tweakChanges intendedTweak ' +
        'hagsState hagsContext hagsBoot').Split()
    $tokens = ('BarqMeasure Observed Unknown AccessDenied Unavailable NotRequested Unsupported Partial NoReplies ' +
        'ToolUnavailable InvalidArtifact InsufficientFrames AmbiguousStream GameNotFound GameExited AmbiguousProcess ' +
        'TimedOut PresentMon WindowsBootEvent100 Fortnite OBS TikTokLiveStudio EpicGamesLauncher Pro Home Other ' +
        'x64 arm64 x86 AC Battery OperatorReported OpticalInstrument VerifiedHighSpeedFootageEstimate ' +
        'CauseUnconfirmed InsufficientEvidence GatewayLoss FrameSpikes ObsRendering ObsEncoding EpicLoss NoTriggerObserved ' +
        'CapturePrivateCreative RepeatGatewayUnderSameLoad RepeatCreativeRoute RepeatWithObsStats CheckInGameNetStats ' +
        'BeforeOnly Incompatible TelemetryUnavailable ObservedDifference NotEstablished CompetitiveScenarioRequired ' +
        'IncompleteConditions MatchNotConfirmed WindowsChanged PowerSourceChanged MultipleTweaksChanged ' +
        'IntendedTweakUnchanged IntendedTweakUnavailable XboxAppVersionChanged HagsEnvironmentChanged HagsSameBoot 2.3.1').Split()
    foreach ($choices in $script:ConditionChoices.Values) { $tokens += $choices }
    function Assert-SafeValue($Item, [string]$Key, [int]$Depth) {
        if ($Depth -gt 12) { throw 'Invalid visit nesting.' }
        if ($Key -ceq 'intendedTweak') {
            if ($Item -isnot [string] -or $Item -cnotin $script:ConditionChoices.intendedTweak) { throw 'Invalid intended tweak.' }
            return
        }
        if ($Key -ceq 'gameMode') {
            if ($Item -isnot [string] -or $Item -cnotin 'On','Off','Default','Unknown') { throw 'Invalid saved Game Mode value.' }
            return
        }
        if ($Key -ceq 'fortniteGpuPreference') {
            if ($Item -isnot [string] -or $Item -cnotin 'WindowsDefault','PowerSaving','HighPerformance','NotFound','Ambiguous','Unknown') {
                throw 'Invalid saved Fortnite GPU preference.'
            }
            return
        }
        if ($Key -ceq 'backgroundRecording') {
            if ($Item -isnot [string] -or $Item -cnotin 'On','Off','Unconfigured','Unknown') {
                throw 'Invalid saved background recording preference.'
            }
            return
        }
        if ($Key -ceq 'xboxStartupState') {
            if ($Item -isnot [string] -or
                $Item -cnotin ($script:XboxStartupStates + @('XboxStartupUnknown','XboxStartupNotInstalled','XboxStartupUnconfigured'))) {
                throw 'Invalid saved Xbox startup state.'
            }
            return
        }
        if ($Key -ceq 'xboxAppVersion') {
            if ($null -ne $Item -and ($Item -isnot [string] -or $Item -cnotmatch '^[0-9]{1,5}(\.[0-9]{1,5}){3}$')) {
                throw 'Invalid Xbox app version.'
            }
            return
        }
        if ($Key -ceq 'hagsState') {
            if ($Item -isnot [string] -or $Item -cnotin 'On','Off','Unknown') { throw 'Invalid effective HAGS state.' }
            return
        }
        if ($Key -ceq 'hagsContext') {
            if ($Item -isnot [string] -or $Item -cnotmatch '^[0-9A-F]{64}$') { throw 'Invalid HAGS context.' }
            return
        }
        if ($Key -ceq 'hagsBoot') {
            $ticks = 0L
            if ($Item -isnot [string] -or $Item -cnotmatch '^[1-9][0-9]{0,18}$' -or
                ![long]::TryParse($Item,[ref]$ticks) -or $ticks -gt [datetime]::MaxValue.Ticks) { throw 'Invalid HAGS boot time.' }
            return
        }
        if ($Key -ceq 'tweakChanges') {
            if ($Item -isnot [array] -or @($Item | Where-Object {
                $_ -isnot [string] -or $_ -cnotin 'gameMode','fortniteGpuPreference','powerPlan','backgroundRecording','xboxStartupState','hagsState'
            }).Count) {
                throw 'Invalid observed tweak changes.'
            }
            return
        }
        if ($null -eq $Item -or $Item -is [bool]) { return }
        if ($Item -is [ValueType] -and $Item -isnot [datetime]) {
            if ([double]::IsNaN($Item) -or [double]::IsInfinity($Item)) { throw 'Invalid report number.' }
            return
        }
        if ($Item -is [string]) {
            if ($Key -eq 'capturedUtc' -and $Item -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{7}Z$') { return }
            if ($Key -in 'visitId','powerPlan' -and $Item -match '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$') { return }
            if ($Item -cin $tokens -or ($Key -eq 'blockers' -and $Item -cin $keys)) { return }
            throw 'Visit contains an unsupported text value.'
        }
        if ($Item -is [array]) {
            foreach ($entry in $Item) { Assert-SafeValue $entry $Key ($Depth+1) }
            return
        }
        $names = if ($Item -is [Collections.IDictionary]) { $Item.Keys } else { $Item.PSObject.Properties.Name }
        foreach ($name in $names) {
            if ($name -cnotin $keys) { throw 'Visit contains an unsupported field.' }
            $child = $null
            if ($Item -is [Collections.IDictionary]) { $child = $Item[$name] }
            else { $child = $Item.PSObject.Properties[$name].Value }
            Assert-SafeValue $child $name ($Depth+1)
        }
    }
    Assert-SafeValue $Value '' 0
}

function Read-BarqVisit([string]$Path) {
    if ([IO.Path]::GetFileName($Path) -ine 'Barq-Measure.json') { throw 'Choose a Barq-Measure.json visit.' }
    if (([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint)) { throw 'Choose a local visit file.' }
    $visit = Read-BarqJsonInput $Path
    Assert-BarqShareable $visit
    if ($visit.kind -cne 'BarqMeasure' -or $visit.schemaVersion -ne 1 -or !$visit.before -or
        $visit.visitId -notmatch '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$') { throw 'Unsupported visit file.' }
    return $visit
}

function Write-BarqVisit($Visit, [string]$Path, [switch]$Replace, [scriptblock]$BeforeCommit) {
    Assert-BarqShareable $Visit
    $json = $Visit | ConvertTo-Json -Depth 12
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $file = [IO.FileStream]::new($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($json + [Environment]::NewLine)
            $file.Write($bytes,0,$bytes.Length)
            $file.Flush($true)
        } finally { $file.Dispose() }
        if ($BeforeCommit) { & $BeforeCommit | Out-Null }
        if ($Replace) { [IO.File]::Replace($temp,$Path,[NullString]::Value) } else { [IO.File]::Move($temp,$Path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

Export-ModuleMember -Function ConvertTo-BarqConditions,ConvertTo-BarqEvidence,Read-BarqJsonInput,Get-BarqSummary,Compare-BarqCapture,Read-BarqVisit,Write-BarqVisit

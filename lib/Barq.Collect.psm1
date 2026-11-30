#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Common.psm1')
$script:Root = Split-Path $PSScriptRoot
$script:PresentMonHash = '364E5D98D4D134BD54DD25C22ED2CA2F4883F8BC3ED6502BEE0C151E3436D30C'

function Start-BarqVerifiedCapture([Diagnostics.ProcessStartInfo]$Info,[string]$ExpectedHash) {
    $stream = [IO.File]::Open($Info.FileName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $digest = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
        finally { $sha.Dispose() }
        if ($digest -cne $ExpectedHash) { return }
        return [Diagnostics.Process]::Start($Info)
    } finally { $stream.Dispose() }
}

function Get-BarqPercentile([double[]]$Sorted, [double]$Quantile) {
    if (!$Sorted.Count) { return $null }
    $index = [Math]::Max(0, [int][Math]::Ceiling($Sorted.Count * $Quantile) - 1)
    [Math]::Round($Sorted[$index], 3)
}

function Read-BarqFrames([string]$Path, [int]$ProcessId, [int]$Duration, [int]$FpsCap) {
    $unavailable = @{status='InsufficientFrames'}
    if (![IO.File]::Exists($Path)) { return $unavailable }
    $rows = @(Import-Csv -LiteralPath $Path | Where-Object {
        $_.PSObject.Properties['MsBetweenPresents'] -and $_.PSObject.Properties['TimeInSeconds'] -and
        $_.PSObject.Properties['SwapChainAddress'] -and $_.PSObject.Properties['ProcessID'] -and
        $_.ProcessID -eq [string]$ProcessId -and $_.SwapChainAddress -match '^(0x)?[a-f0-9]+$'
    })
    $chains = @($rows | Group-Object SwapChainAddress | Sort-Object Count -Descending)
    if (!$chains.Count) { return $unavailable }
    if ($chains.Count -gt 1 -and $chains[1].Count -ge $chains[0].Count * 0.75) {
        return @{status='AmbiguousStream'}
    }
    $times = [Collections.Generic.List[double]]::new()
    $spikes = [Collections.Generic.List[object]]::new()
    $first = $null
    $last = $null
    $spikeCount = 0
    $threshold = if ($FpsCap -gt 0) { [Math]::Max(25, 3000.0 / $FpsCap) } else { 25 }
    foreach ($row in $chains[0].Group) {
        $timestamp = 0.0
        $interval = 0.0
        $style = [Globalization.NumberStyles]::Float
        $culture = [Globalization.CultureInfo]::InvariantCulture
        if (![double]::TryParse($row.TimeInSeconds,$style,$culture,[ref]$timestamp) -or
            [double]::IsNaN($timestamp) -or [double]::IsInfinity($timestamp) -or $timestamp -lt 0 -or
            ($null -ne $last -and $timestamp -le $last)) { continue }
        if ($null -eq $first) { $first = $timestamp; $last = $timestamp; continue }
        $last = $timestamp
        if (![double]::TryParse($row.MsBetweenPresents,$style,$culture,[ref]$interval) -or
            [double]::IsNaN($interval) -or $interval -le 0 -or $interval -gt 1000 * $Duration) { continue }
        $times.Add($interval)
        if ($interval -ge $threshold) {
            $spikeCount++
            if ($spikes.Count -lt 20) {
                $spikes.Add(@{offsetSeconds=[Math]::Round($timestamp-$first,3); frameMs=[Math]::Round($interval,3)})
            }
        }
    }
    if ($times.Count -lt 60 -or $last - $first -lt $Duration * 0.85 -or
        $times.Count -lt ($chains[0].Count - 1) * 0.95) { return $unavailable }
    $sorted = $times.ToArray()
    [Array]::Sort($sorted)
    @{
        status='Observed'; source='PresentMon'; version='2.3.1'; sampleCount=$sorted.Count
        coverageSeconds=[Math]::Round($last-$first,3); p50Ms=(Get-BarqPercentile $sorted 0.50)
        p95Ms=(Get-BarqPercentile $sorted 0.95); p99Ms=(Get-BarqPercentile $sorted 0.99)
        maxMs=(Get-BarqPercentile $sorted 1); spikeThresholdMs=[Math]::Round($threshold,3)
        spikeCount=$spikeCount; spikes=$spikes.ToArray()
    }
}

function Get-BarqBoot {
    try {
        $event = Get-WinEvent -FilterHashtable @{
            LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=100
        } -MaxEvents 1 -ErrorAction Stop
        $xml = [xml]$event.ToXml()
        $data = @{}
        foreach ($field in $xml.Event.EventData.Data) { $data[$field.Name] = $field.'#text' }
        if (!$data['BootTime'] -or [long]$data['BootTime'] -le 0) { return @{status='Unknown'} }
        @{
            status='Observed'; source='WindowsBootEvent100'; totalMs=[long]$data['BootTime']
            mainPathMs=[long]$data['MainPathBootTime']; postBootMs=[long]$data['BootPostBootTime']
            ageHours=[Math]::Round([Math]::Max(0,([datetime]::Now-$event.TimeCreated).TotalHours),2)
        }
    } catch { @{status=(Get-BarqFailureStatus $_)} }
}

function Get-BarqProcessSamples {
    $roles = @{
        'FortniteClient-Win64-Shipping'='Fortnite'
        'obs64'='OBS'; 'obs32'='OBS'; 'TikTokLiveStudio'='TikTokLiveStudio'
        'EpicGamesLauncher'='EpicGamesLauncher'
    }
    $processes = @(Get-Process -Name @($roles.Keys) -ErrorAction SilentlyContinue)
    foreach ($process in $processes) {
        try {
            [pscustomobject]@{
                id=$process.Id; instance=$process.StartTime.Ticks; role=$roles[$process.ProcessName]
                cpu=$process.TotalProcessorTime.TotalSeconds; memory=$process.WorkingSet64 / 1MB
            }
        } catch {} finally { $process.Dispose() }
    }
}

function Get-BarqPingTargets([string]$Region) {
    $gateway = $null
    try {
        $routes = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
            Where-Object { $_.NextHop -ne '0.0.0.0' } | Sort-Object @{Expression={ $_.RouteMetric + $_.InterfaceMetric }})
        if ($routes.Count) { $gateway = [ipaddress]::Parse($routes[0].NextHop) }
    } catch {
        # NetTCPIP may be unavailable. Use the local IPv4 gateway only when it is unambiguous.
        $addresses = @([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
            Where-Object OperationalStatus -eq Up | ForEach-Object { $_.GetIPProperties().GatewayAddresses } |
            ForEach-Object { $_.Address } | Where-Object AddressFamily -eq InterNetwork | Select-Object -Unique)
        if ($addresses.Count -eq 1) { $gateway = $addresses[0] }
    }
    $epic = $null
    $endpoints = @{Bahrain='bah'; Mumbai='mum'; Virginia='va'; Germany='de'; Tokyo='tok'; Sydney='syd'; SaoPaulo='sao'}
    if ($endpoints.ContainsKey($Region)) {
        try {
            $task = [Net.Dns]::GetHostAddressesAsync("ping-$($endpoints[$Region]).ds.on.epicgames.com")
            if ($task.Wait(2500)) {
                $epic = $task.Result | Where-Object AddressFamily -eq InterNetwork | Select-Object -First 1
            }
        } catch {}
    }
    @{gateway=$gateway; epic=$epic}
}

function Get-BarqPingResult($Probe) {
    if (!$Probe.target) { return @{status=$Probe.missing} }
    $sorted = $Probe.replies.ToArray()
    [Array]::Sort($sorted)
    $completed = $Probe.sent - $Probe.errors
    $status = if (!$completed) {'Unavailable'} elseif ($Probe.errors) {'Partial'}
        elseif (!$sorted.Count) {'NoReplies'} else {'Observed'}
    @{
        status=$status; sent=$Probe.sent; replies=$sorted.Count; errors=$Probe.errors
        lossPct=$(if ($completed -gt 0) {[Math]::Round(100 * ($completed-$sorted.Count) / $completed,2)} else {$null})
        p50Ms=(Get-BarqPercentile $sorted 0.50); p95Ms=(Get-BarqPercentile $sorted 0.95)
    }
}

function Invoke-BarqCollect($Conditions, $Inspect, [string]$DataRoot) {
    $duration = $Conditions.durationSeconds
    $frameStatus = 'NotRequested'
    $target = $null
    $candidates = @()
    $presentMon = $null
    $raw = $null
    $boot = Get-BarqBoot
    $targets = Get-BarqPingTargets $Conditions.epicEndpoint
    $probes = @{}
    foreach ($kind in 'gateway','epic') {
        $missing = if ($kind -eq 'epic' -and $Conditions.epicEndpoint -eq 'Off') {'NotRequested'} else {'Unavailable'}
        $probes[$kind] = @{target=$targets[$kind]; missing=$missing; sent=0; errors=0; task=$null
            ping=[Net.NetworkInformation.Ping]::new(); replies=[Collections.Generic.List[double]]::new()}
    }
    $processHistory = @{}
    $clock = [Diagnostics.Stopwatch]::new()
    $delay = if ($Conditions.scenario -eq 'PrivateCreative') {5} else {0}
    try {
        if ($Conditions.scenario -eq 'PrivateCreative') {
            $candidates = @(Get-Process -Name 'FortniteClient-Win64-Shipping' -ErrorAction SilentlyContinue)
            $frameStatus = 'GameNotFound'
            if ($candidates.Count -gt 1) { $frameStatus = 'AmbiguousProcess' }
            if ($candidates.Count -eq 1) {
                $target = $candidates[0]
                $exe = Join-Path $script:Root 'vendor\PresentMon\PresentMon-2.3.1-x64.exe'
                $frameStatus = 'ToolUnavailable'
                if ($Inspect.architecture -ne 'x64') {
                    $frameStatus = 'Unsupported'
                } elseif ([IO.File]::Exists($exe)) {
                    try {
                        $raw = Join-Path (Join-Path $DataRoot 'Raw') ([guid]::NewGuid().ToString('N'))
                        $null = [IO.Directory]::CreateDirectory($raw)
                        $csv = Join-Path $raw 'frames.csv'
                        $session = 'Barq-' + [guid]::NewGuid().ToString('N')
                        $arguments = "--process_id $($target.Id) --v1_metrics --no_track_input --delay $delay --timed $duration --terminate_after_timed --session_name $session --output_file `"$csv`""
                        $info = [Diagnostics.ProcessStartInfo]::new($exe,$arguments)
                        $info.UseShellExecute = $false
                        $info.CreateNoWindow = $true
                        $info.RedirectStandardOutput = $true
                        $info.RedirectStandardError = $true
                        $presentMon = Start-BarqVerifiedCapture $info $script:PresentMonHash
                        if (!$presentMon) { $frameStatus = 'InvalidArtifact' }
                        else {
                            $stdout = $presentMon.StandardOutput.ReadToEndAsync()
                            $stderr = $presentMon.StandardError.ReadToEndAsync()
                            $frameStatus = 'Pending'
                        }
                    } catch { $frameStatus = Get-BarqFailureStatus $_; Write-BarqError $DataRoot 'PresentMon' $_.Exception }
                }
            }
        }
        $clock.Start()
        for ($tick = 0; $tick -le $duration; $tick++) {
            $wait = [int](1000 * ($delay+$tick) - $clock.ElapsedMilliseconds)
            if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
            foreach ($probe in $probes.Values) {
                if ($probe.task) {
                    try {
                        $reply = $probe.task.GetAwaiter().GetResult()
                        if ($reply.Status -eq 'Success') { $probe.replies.Add([double]$reply.RoundtripTime) }
                    } catch { $probe.errors++ }
                    $probe.task = $null
                }
                if ($tick -lt $duration -and $probe.target) {
                    $probe.sent++
                    try { $probe.task = $probe.ping.SendPingAsync([ipaddress]$probe.target, 750) }
                    catch { $probe.errors++ }
                }
            }
            $elapsed = $clock.Elapsed.TotalSeconds
            foreach ($sample in @(Get-BarqProcessSamples)) {
                $key = "$($sample.id):$($sample.instance)"
                if (!$processHistory.ContainsKey($key)) {
                    $processHistory[$key] = @{role=$sample.role; first=$elapsed; cpu=$sample.cpu
                        last=$elapsed; lastCpu=$sample.cpu; peakMiB=0.0; samples=0}
                }
                $row = $processHistory[$key]
                $row.last = $elapsed
                $row.lastCpu = $sample.cpu
                $row.peakMiB = [Math]::Max($row.peakMiB,$sample.memory)
                $row.samples++
            }
        }
        $frames = @{status=$frameStatus}
        if ($presentMon) {
            if (!$presentMon.WaitForExit(8000)) { $frames.status = 'TimedOut' }
            elseif ($presentMon.ExitCode -ne 0) {
                $details = $stderr.Result + $stdout.Result
                $frames.status = if ($details -match 'access.denied|administrator|privilege|0x00000005|error 5') {'AccessDenied'} else {'Unavailable'}
            } elseif ($target.HasExited) { $frames.status = 'GameExited' }
            else { $frames = Read-BarqFrames $csv $target.Id $duration $Conditions.fpsCap }
        }
        $processes = @(foreach ($row in ($processHistory.Values | Sort-Object { $_.role })) {
            $window = $row.last - $row.first
            @{
                role=$row.role; samples=$row.samples; coverageSeconds=[Math]::Round($window,2)
                peakWorkingSetMiB=[Math]::Round($row.peakMiB,1)
                meanCpuPct=$(if ($window -gt 0 -and $row.lastCpu -ge $row.cpu) {
                    [Math]::Round(100 * ($row.lastCpu-$row.cpu) / $window / $Inspect.logicalProcessors,2)
                } else {$null})
            }
        })
        @{
            frames=$frames; boot=$boot; processes=$processes
            gateway=(Get-BarqPingResult $probes.gateway); epic=(Get-BarqPingResult $probes.epic)
        }
    } finally {
        foreach ($probe in $probes.Values) { $probe.ping.Dispose() }
        if ($presentMon) {
            if (!$presentMon.HasExited) { try { $presentMon.Kill(); $null = $presentMon.WaitForExit(2000) } catch {} }
            $presentMon.Dispose()
        }
        foreach ($candidate in $candidates) { $candidate.Dispose() }
    }
}

Export-ModuleMember -Function Invoke-BarqCollect,Read-BarqFrames,Get-BarqPercentile,Get-BarqPingResult

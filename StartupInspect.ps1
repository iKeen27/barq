#requires -Version 5.1
[CmdletBinding()]
param([ValidateRange(1,5)][int]$SampleSeconds=1,[switch]$SaveReport,[string]$DataRoot)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.StartupPolicy.psm1')

function Resolve-LocalExecutable([string]$Command) {
    if (!$Command) { return $null }
    $expanded = [Environment]::ExpandEnvironmentVariables($Command.Trim())
    $pattern = '^(?:"(?<file>[a-z]:\\[^"]+\.exe)"|(?<file>[a-z]:\\[^\s"]+\.exe))(?=\s|$)'
    $match = [regex]::Match($expanded,$pattern,[Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (!$match.Success) { return $null }
    $path = $match.Groups['file'].Value
    try {
        $full = [IO.Path]::GetFullPath($path)
        if ($path -ine $full -or $full.Substring(2).Contains(':') -or
            [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full)).DriveType -ne 'Fixed') { return $null }
        for ($part = $full; $part; $part = [IO.Path]::GetDirectoryName($part)) {
            if ([IO.File]::GetAttributes($part) -band [IO.FileAttributes]::ReparsePoint) { return $null }
        }
        return $full
    } catch { return $null }
}

function Get-ProcessSamples {
    foreach ($process in (Get-Process)) {
        try {
            [pscustomobject]@{
                id=$process.Id; name=$process.ProcessName; path=$process.Path
                started=$process.StartTime.Ticks; cpu=$process.TotalProcessorTime.TotalSeconds
                workingSetMiB=[Math]::Round($process.WorkingSet64 / 1MB,1)
            }
        } catch {
            [pscustomobject]@{id=$process.Id; name=$process.ProcessName; path=$null; started=$null; cpu=$null; workingSetMiB=$null}
        } finally { $process.Dispose() }
    }
}

$first = @{}
foreach ($item in (Get-ProcessSamples)) {$first[$item.id]=$item}
$timer = [Diagnostics.Stopwatch]::StartNew()
Start-Sleep -Seconds $SampleSeconds
$current = @(Get-ProcessSamples)
$timer.Stop()
$duration = $timer.Elapsed.TotalSeconds
$byExecutable = @{}
$processRows = @(foreach ($item in $current) {
    $prior = $first[$item.id]
    $cpu = if ($prior -and $null -ne $item.started -and $prior.started -eq $item.started -and $item.cpu -ge $prior.cpu) {
        [Math]::Round(100 * ($item.cpu-$prior.cpu) / $duration / [Environment]::ProcessorCount,2)
    } else { $null }
    $cost = [pscustomobject]@{
        meanCpuPct=$cpu; workingSetMiB=$item.workingSetMiB
        status=$(if ($null -ne $cpu) {'Observed'} elseif ($null -ne $item.workingSetMiB) {'Partial'} else {'Unavailable'})
    }
    $exe = Resolve-LocalExecutable ('"' + $item.path + '"')
    if ($exe) {
        if (!$byExecutable.ContainsKey($exe)) { $byExecutable[$exe] = [Collections.Generic.List[object]]::new() }
        $byExecutable[$exe].Add($cost)
    }
    [pscustomobject]@{name=$item.name; id=$item.id; executable=$exe; cost=$cost}
})

$metadata = @{}
function New-StartupRecord([string]$Source,[string]$Name,[string]$State,[string]$Command,$DemandStart,
    [string]$Location,[string[]]$TriggerTypes = @(),[bool]$TriggerDetailsKnown = $false) {
    $path = Resolve-LocalExecutable $Command
    $details = $null
    $costs = @()
    if ($path) {
        if (!$metadata.ContainsKey($path)) {
            try { $metadata[$path] = [Diagnostics.FileVersionInfo]::GetVersionInfo($path) }
            catch { $metadata[$path] = $null }
        }
        $details=$metadata[$path]
        if ($byExecutable.ContainsKey($path)) { $costs=$byExecutable[$path].ToArray() }
    }
    $company = Get-BarqProperty $details 'CompanyName'
    $review = Get-BarqStartupReview -Source $Source -Name $Name -Executable $path -Command $Command -Publisher $company `
        -AllowDemandStart $DemandStart -TriggerTypes $TriggerTypes -TriggerDetailsKnown $TriggerDetailsKnown
    [pscustomobject]@{
        source=$Source; location=$Location; name=$Name; state=$State; executable=$path
        publisher=$company; publisherSource=$(if ($company) {'FileMetadata'} else {'Unknown'})
        function=(Get-BarqProperty $details 'FileDescription')
        allowDemandStart=$(if ($DemandStart -is [bool]) {$DemandStart} else {$null})
        activeTriggerTypes=$TriggerTypes; demandStart=$review.demandStart; triggerScope=$review.triggerScope
        protection=$review.protection; reviewReasons=$review.reasons
        observedResources=$costs; disposition=$review.disposition
    }
}

$sections = [ordered]@{
    Logon={
        Get-CimInstance Win32_StartupCommand | ForEach-Object {
            New-StartupRecord 'Logon' $_.Name 'Listed' $_.Command $null $_.Location
        }
    }
    Services={
        Get-CimInstance Win32_Service | ForEach-Object {
            New-StartupRecord 'Service' $_.Name ($_.'StartMode' + '/' + $_.State) $_.PathName $null 'Services'
        }
    }
    ScheduledTasks={
        Get-ScheduledTask | ForEach-Object {
            $actions = @($_.Actions)
            $exe = if ($actions.Count -eq 1) { Get-BarqProperty $actions[0] 'Execute' }
            if ($exe) { $exe = '"' + $exe.Trim('"') + '"' }
            $demand = Get-BarqProperty $_.Settings 'AllowDemandStart'
            $triggers = @($_.Triggers | Where-Object { $null -ne $_ })
            $classes = [Collections.Generic.List[string]]::new()
            $known = $true
            foreach ($trigger in $triggers) {
                $enabled = Get-BarqProperty $trigger 'Enabled'
                $type = Get-BarqProperty (Get-BarqProperty $trigger 'CimClass') 'CimClassName'
                if ($enabled -isnot [bool] -or !$type) { $known = $false; continue }
                if ($enabled) { $classes.Add($type) }
            }
            New-StartupRecord 'ScheduledTask' ($_.TaskPath + $_.TaskName) $_.State $exe $demand $_.TaskPath $classes.ToArray() $known
        }
    }
    StartupFolders={
        foreach ($name in 'Startup','CommonStartup') {
            $directory = [Environment]::GetFolderPath($name)
            if (!$directory) { continue }
            foreach ($entry in (Get-ChildItem -LiteralPath $directory -File | Where-Object Name -NE 'desktop.ini')) {
                $command = if ($entry.Extension -ieq '.exe') { '"' + $entry.FullName + '"' }
                New-StartupRecord $name $entry.Name 'Present' $command $null $directory
            }
        }
    }
}
$reports = [ordered]@{}
foreach ($key in $sections.Keys) {
    $items = [Collections.Generic.List[object]]::new()
    $status = 'Observed'
    try { & $sections[$key] | ForEach-Object { $items.Add($_) } }
    catch { $status = if ($items.Count) {'Partial'} else {Get-BarqFailureStatus $_} }
    $reports[$key] = [pscustomobject]@{status=$status; entries=$items.ToArray()}
}
$running = @(foreach ($process in $processRows) {
    $record = New-StartupRecord 'Process' $process.name 'Running' ('"' + $process.executable + '"') $null
    $record.observedResources = @($process.cost)
    $record
})
$reports['RunningProcesses'] = [pscustomobject]@{status='Observed'; entries=$running}
$report = [pscustomobject]@{
    sampleSeconds=[Math]::Round($duration,2); visibility='LocalOnly'; sections=[pscustomobject]$reports
    reportPath=$null
}
if ($SaveReport) {
    if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
    $dir = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'Startup'))
    $destination = Join-Path $dir.FullName ("Startup-{0}.json" -f [guid]::NewGuid().ToString('N'))
    [IO.File]::WriteAllText($destination,($report | ConvertTo-Json -Depth 8))
    $report.reportPath = $destination
}
$report

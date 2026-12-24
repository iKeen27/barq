#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('CleanupPreview','ExportHelper','StartupReview','XboxServices')][string]$Action,
    [ValidateSet(14,30,60,90)][int]$AgeDays = 14,
    [string]$Path
)

$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

switch ($Action) {
    'CleanupPreview' {
        $result = & (Join-Path $PSScriptRoot 'SmartCleanup.ps1') -MinimumAgeDays $AgeDays
        [pscustomobject]@{
            planId = $result.planId
            planPath = $result.planPath
            status = $result.status
            count = [int]$result.count
            logicalBytes = [long]$result.logicalBytes
            scannedEntries = [int]$result.scannedEntries
            scanLimitReached = [bool]$result.scanLimitReached
            skippedEntries = [int]$result.skippedEntries
            minimumAgeDays = [int]$result.minimumAgeDays
            sample = @($result.sample)
        } | ConvertTo-Json -Depth 6 -Compress
    }
    'ExportHelper' {
        if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Choose a destination path.' }
        $result = & (Join-Path $PSScriptRoot 'Export-CleanupPreview.ps1') -Path $Path
        [pscustomobject]@{ status = $result.status } | ConvertTo-Json -Depth 3 -Compress
    }
    'StartupReview' {
        $raw = & (Join-Path $PSScriptRoot 'StartupInspect.ps1') -SaveReport
        $sections = @(foreach ($prop in $raw.sections.PSObject.Properties) {
            $section = $prop.Value
            $entries = @($section.entries | Select-Object -First 25 | ForEach-Object {
                $cost = if ($_.observedResources -and $_.observedResources.Count -gt 0) { $_.observedResources[0] } else { $null }
                [pscustomobject]@{
                    name = $_.name
                    source = $_.source
                    state = $_.state
                    publisher = $_.publisher
                    protection = $_.protection
                    workingSetMiB = if ($cost) { $cost.workingSetMiB } else { $null }
                    meanCpuPct = if ($cost) { $cost.meanCpuPct } else { $null }
                }
            })
            [pscustomobject]@{
                key = $prop.Name
                status = $section.status
                count = @($section.entries).Count
                entries = $entries
            }
        })
        [pscustomobject]@{
            sampleSeconds = $raw.sampleSeconds
            reportPath = $raw.reportPath
            sections = $sections
        } | ConvertTo-Json -Depth 5 -Compress
    }
    'XboxServices' {
        $result = & (Join-Path $PSScriptRoot 'XboxServices.ps1')
        [pscustomobject]@{
            services = @($result.services)
        } | ConvertTo-Json -Depth 4 -Compress
    }
}

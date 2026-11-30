#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Common.psm1')

function ConvertTo-BarqHagsSnapshot($Observation) {
    $boot = Get-BarqProperty $Observation 'bootTime'
    $build = Get-BarqProperty $Observation 'windowsBuild'
    $machine = Get-BarqProperty $Observation 'machineToken'
    $adapters = @(Get-BarqProperty $Observation 'adapters')
    if ($boot -isnot [string] -or !$boot -or !$build -or !$machine -or !$adapters.Count) { return }
    $known = @($adapters | Where-Object { (Get-BarqProperty $_ 'enabled') -is [bool] })
    if (!$known.Count) { return }
    $layout = @($adapters | ForEach-Object {
        $enabled = Get-BarqProperty $_ 'enabled'
        [ordered]@{
            name=(Get-BarqProperty $_ 'name'); driverModel=(Get-BarqProperty $_ 'driverModel')
            driverVersion=(Get-BarqProperty $_ 'driverVersion'); device=(Get-BarqProperty $_ 'device')
            driverSupport=(Get-BarqProperty $_ 'driverSupport'); known=($enabled -is [bool])
        }
    })
    [pscustomobject]@{schema=1; boot=$boot; build=$build; machine=$machine;
        layout=(ConvertTo-Json -InputObject $layout -Compress); effective=@($known | ForEach-Object { $_.enabled });
        savedOverride=(Get-BarqProperty $Observation 'savedOverride'); overrideStatus=(Get-BarqProperty $Observation 'overrideStatus')}
}

function Get-BarqHagsMeasureEvidence($Observation,[string]$VisitId) {
    $snapshot = ConvertTo-BarqHagsSnapshot $Observation
    $target = Get-BarqHagsOpposite $snapshot
    if (!$snapshot -or !$target -or $snapshot.effective.Count -ne @($Observation.adapters).Count -or
        @($Observation.adapters | Where-Object { !$_.driverVersion -or !$_.device }).Count) { return }
    $identity = ConvertTo-Json -InputObject @($VisitId,$snapshot.machine,$snapshot.build,$snapshot.layout) -Compress
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $context = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity))).Replace('-','') }
    finally { $sha.Dispose() }
    @{hagsState=$(if ($target -ceq 'Off') {'On'} else {'Off'}); hagsContext=$context; hagsBoot=$snapshot.boot}
}

function Compare-BarqHagsSnapshot($Original,$Current) {
    if (!$Original) { return 'HagsNoBaseline' }
    if (!$Current -or (Get-BarqProperty $Original 'schema') -ne 1) { return 'HagsComparisonUnavailable' }
    if ($Original.machine -cne $Current.machine -or $Original.build -cne $Current.build -or
        $Original.layout -cne $Current.layout) { return 'HagsEnvironmentChanged' }
    $originalBoot = 0L
    $currentBoot = 0L
    if (![long]::TryParse([string]$Original.boot,[ref]$originalBoot) -or
        ![long]::TryParse([string]$Current.boot,[ref]$currentBoot) -or
        $currentBoot -lt $originalBoot) { return 'HagsComparisonUnavailable' }
    if ($currentBoot -eq $originalBoot) { return 'HagsSameBoot' }
    if (($Original.effective -join ',') -cne ($Current.effective -join ',')) { return 'HagsEffectiveChanged' }
    if ($Original.overrideStatus -eq 'Unknown' -or $Current.overrideStatus -eq 'Unknown') { return 'HagsEffectiveMatches' }
    if ($Original.overrideStatus -cne $Current.overrideStatus -or
        [string]$Original.savedOverride -cne [string]$Current.savedOverride) { return 'HagsOverrideDiffers' }
    return 'HagsMatchesBaseline'
}

function Get-BarqHagsOpposite($Snapshot) {
    if (!$Snapshot) { return }
    $states = @($Snapshot.effective | Select-Object -Unique)
    if ($states.Count -eq 1) {
        if ($states[0]) { return 'Off' }
        return 'On'
    }
}

function Get-BarqHagsTracking([string]$DataRoot,$Observation) {
    $path = Join-Path $DataRoot 'Hags\Baseline.json'
    $current = ConvertTo-BarqHagsSnapshot $Observation
    $result = [ordered]@{status='HagsNoBaseline'; original=$null; canSave=[bool]$current;
        availableTarget=(Get-BarqHagsOpposite $current); testTarget=$null; targetResult=$null}
    if (![IO.File]::Exists($path)) {
        return [pscustomobject]$result
    }
    try {
        if ([IO.FileInfo]::new($path).Length -gt 65536) { throw 'The HAGS baseline is too large.' }
        $original = ConvertFrom-Json ([IO.File]::ReadAllText($path))
        $result.status = Compare-BarqHagsSnapshot $original $current
        $result.original = $original
        $target = Get-BarqProperty $original 'testTarget'
        if ($target -cin 'On','Off' -and $target -ceq (Get-BarqHagsOpposite $original)) {
            $result.testTarget = $target
            if ($result.status -cin 'HagsEffectiveChanged','HagsEffectiveMatches','HagsOverrideDiffers','HagsMatchesBaseline') {
                $expected = $target -ceq 'On'
                $mismatches = @($current.effective | Where-Object { $_ -ne $expected })
                $result.targetResult = if (!$mismatches.Count) {'HagsTargetReached'} else {'HagsTargetNotReached'}
            }
        }
    } catch {
        $result.status = 'HagsComparisonUnavailable'
        $result.original = $null
    }
    [pscustomobject]$result
}

function Save-BarqHagsBaseline([string]$DataRoot,$Observation,[ValidateSet('On','Off')][string]$Target) {
    $snapshot = ConvertTo-BarqHagsSnapshot $Observation
    if (!$snapshot) { throw 'A boot and an effective HAGS observation are required.' }
    if ($Target) {
        if ($Target -cne (Get-BarqHagsOpposite $snapshot)) { throw 'The test target must be the opposite of the reported HAGS state.' }
        $snapshot | Add-Member -NotePropertyName testTarget -NotePropertyValue $Target
    }
    $folder = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'Hags')).FullName
    $path = Join-Path $folder 'Baseline.json'
    $id = [guid]::NewGuid().ToString('N')
    $temporary = Join-Path $folder "$id.tmp"
    try {
        [IO.File]::WriteAllText($temporary,($snapshot | ConvertTo-Json -Compress -Depth 5),[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($path)) {
            [IO.File]::Replace($temporary,$path,(Join-Path $folder "Baseline-$id.json"))
        } else { [IO.File]::Move($temporary,$path) }
    } finally { [IO.File]::Delete($temporary) }
}

Export-ModuleMember -Function Get-BarqHagsTracking,Save-BarqHagsBaseline,Compare-BarqHagsSnapshot,Get-BarqHagsMeasureEvidence

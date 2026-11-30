#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High',DefaultParameterSetName='Preview')]
param(
    [Parameter(ParameterSetName='Preview')][ValidateRange(14,365)][int]$MinimumAgeDays=14,
    [Parameter(Mandatory,ParameterSetName='Apply')][switch]$Apply,
    [Parameter(Mandatory,ParameterSetName='Apply')][ValidatePattern('^[a-f0-9]{32}$')][string]$PlanId,
    [Parameter(Mandatory,ParameterSetName='Apply')][ValidateRange(1,10000)][int[]]$Select,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$LabCase,
    [switch]$HyperVGuest,
    [switch]$NormalTempLab,
    [Parameter(ParameterSetName='Apply')][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$PreviewHash,
    [Parameter(ParameterSetName='Preview')][string]$DataRoot
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Cleanup.psm1')
$profile = [Environment]::GetFolderPath('LocalApplicationData')
if ($Apply -and !$LabCase) { throw 'ApplyUnavailable: this build has not qualified customer cleanup.' }
if ($NormalTempLab -and !$HyperVGuest) { throw 'Normal Temp lab requires Hyper-V qualification mode.' }
if ($HyperVGuest) {
    if (!$LabCase -or ($Apply -and !$PreviewHash)) { throw 'A cleanup lab case and approved preview are required.' }
    $guard = Join-Path $PSScriptRoot 'lab\CleanupGuestGuard.ps1'
    if (![IO.File]::Exists($guard)) { throw 'Cleanup qualification package required.' }
    . $guard
    $caseDirectory = Join-Path (Get-BarqCleanupGuestRoot) $LabCase
    Assert-BarqCleanupLabDirectory $caseDirectory
    Assert-BarqCleanupLabDirectory (Join-Path $caseDirectory 'Temp')
    Assert-BarqCleanupLabDirectory (Join-Path $caseDirectory 'Plans')
}
if ($LabCase) {
    if (!$HyperVGuest) {
        $user = [Security.Principal.WindowsIdentity]::GetCurrent()
        try {
            if (($user.Name -split '\\')[-1] -cne 'WDAGUtilityAccount') { throw 'Lab mode requires Windows Sandbox.' }
        } finally { $user.Dispose() }
        $caseDirectory = Join-Path (Join-Path $profile 'Barq\CleanupLab') $LabCase
    }
    if ($NormalTempLab) {
        $root = Resolve-BarqCleanupRoot (Join-Path $profile 'Temp')
        $fixture = Get-BarqCleanupFixtureRoot $root $LabCase
        Assert-BarqCleanupLabDirectory $fixture
        $null = Resolve-BarqCleanupRoot $fixture
    } else {
        $root = Resolve-BarqCleanupRoot (Join-Path $caseDirectory 'Temp')
        $fixture = $root
    }
    $plans = Join-Path $caseDirectory 'Plans'
} else {
    $root = Resolve-BarqCleanupRoot (Join-Path $profile 'Temp')
    if (!$DataRoot) { $DataRoot = Join-Path $profile 'Barq' }
    $plans = Join-Path $DataRoot 'Cleanup'
}
if ($HyperVGuest) { $allowed = @(Get-BarqCleanupFixtureNames | ForEach-Object { Join-Path $fixture $_ }) }

if (!$Apply) {
    $preview = New-BarqCleanupPlan $root $MinimumAgeDays
    $destination = Join-Path $plans "$($preview.planId).json"
    $hash = $null
    if (!$WhatIfPreference) {
        $null = [IO.Directory]::CreateDirectory($plans)
        $hash = Write-BarqCleanupRecord $preview $destination -IncludeHash:$HyperVGuest
    } else { $destination = $null }
    $candidateBytes = 0L
    foreach ($candidate in $preview.candidates) { $candidateBytes += $candidate.bytes }
    $visibleCandidates = if ($HyperVGuest) {
        $preview.candidates | Where-Object path -CIn $allowed
    } else { $preview.candidates }
    $sample = @($visibleCandidates | Sort-Object @{Expression='bytes';Descending=$true},number | Select-Object -First 20 | ForEach-Object {
        [pscustomobject]@{relativePath=$_.path.Substring($root.Length + 1); logicalBytes=$_.bytes}
    })
    $result = [pscustomobject]@{
        planId=$preview.planId; planPath=$destination; status=$preview.scanStatus
        count=$preview.candidates.Count; logicalBytes=[long]$candidateBytes
        scannedEntries=$preview.scannedEntries; scanLimitReached=$preview.scanLimitReached
        skippedEntries=$preview.skippedEntries
        minimumAgeDays=$preview.minimumAgeDays; sample=$sample
    }
    if ($HyperVGuest) {
        $candidates = @($visibleCandidates | Where-Object { $null -ne $_ })
        Add-Member -InputObject $result -NotePropertyMembers @{previewHash=$hash; candidates=$candidates}
    }
    return $result
}

$lock = [IO.File]::Open((Join-Path $plans 'Cleanup.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $plan = Read-BarqCleanupPlan (Join-Path $plans "$PlanId.json") $root $PlanId $PreviewHash
    $ids = @($Select | Sort-Object -Unique)
    $selected = @($plan.candidates | Where-Object { $_.number -in $ids })
    if ($ids.Count -ne $Select.Count -or $selected.Count -ne $ids.Count -or
        @($selected.number | Sort-Object -Unique).Count -ne $ids.Count) {
        throw 'Select unique candidate numbers from the preview.'
    }
    if ($HyperVGuest) {
        if (@($selected | Where-Object path -CNotIn $allowed).Count) { throw 'OutsideApprovedScope' }
    }
    if (!$PSCmdlet.ShouldProcess("$($ids.Count) lab candidates from $PlanId",'Permanently delete the selected files')) { return }
    $operationId = [guid]::NewGuid().ToString('N')
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root))
    $freeBefore = $drive.AvailableFreeSpace
    $rows = @(foreach ($file in $selected) {
        $logPath = Join-Path $plans "$operationId-$($file.number)"
        Write-BarqCleanupRecord @{stage='Intent'; planId=$PlanId; number=$file.number} ($logPath + '-intent.json')
        $status = Invoke-BarqCleanupCandidate $file $root $plan.cutoffTicks
        $entry = [pscustomobject]@{number=$file.number; status=$status; logicalBytes=$(if ($status -eq 'Removed') {[long]$file.bytes} else {0L})}
        Write-BarqCleanupRecord $entry ($logPath + '-result.json')
        $entry
    })
    $freeAfter = $drive.AvailableFreeSpace
    $removed = @($rows | Where-Object status -eq 'Removed')
    $logical = 0L
    foreach ($entry in $removed) { $logical += $entry.logicalBytes }
    [pscustomobject]@{
        operationId=$operationId; items=$rows; removed=$removed.Count
        removedLogicalBytes=[long]$logical; observedFreeSpaceDeltaBytes=$freeAfter-$freeBefore
    }
} finally { $lock.Dispose() }

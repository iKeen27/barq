#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$labRoot = Get-BarqCleanupGuestRoot
$runId = [guid]::NewGuid().ToString('N')
$run = Join-Path $labRoot "PreviewVerification-$runId"
$packageRoot = Split-Path $PSScriptRoot -Parent
$temp = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp'
$fixture = Join-Path $temp "BarqPreviewVerification-$runId"
Assert-BarqCleanupLabDirectory $fixture
Assert-BarqCleanupLabDirectory $run
$null = [IO.Directory]::CreateDirectory($fixture)
$null = [IO.Directory]::CreateDirectory($run)
$data = Join-Path $run 'Data'
$screenshots = Join-Path $run 'Screenshots'
$old = [datetime]::UtcNow.AddDays(-45)
$selected = Join-Path $fixture 'selected.tmp'
$unselected = Join-Path $fixture 'unselected.tmp'
$recent = Join-Path $fixture 'recent.tmp'
foreach ($path in $selected,$unselected,$recent) {
    $stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.WriteByte(42) } finally { $stream.Dispose() }
    if ($path -ne $recent) {
        [IO.File]::SetCreationTimeUtc($path,$old)
        [IO.File]::SetLastWriteTimeUtc($path,$old)
    }
}

& (Join-Path $packageRoot 'Start-Barq.ps1') -DataRoot $data -SmokeDirectory $screenshots -SmokeCleanup
$reports = @(Get-ChildItem -LiteralPath (Join-Path $data 'Cleanup') -File -Filter '*.json')
if ($reports.Count -ne 1) { throw 'Expected one report saved by Preview cleanup.' }
$plan = [IO.File]::ReadAllText($reports[0].FullName) | ConvertFrom-Json
$oldRows = @($plan.candidates | Where-Object path -In @($selected,$unselected))
if ($plan.root -ine $temp -or $oldRows.Count -ne 2 -or $recent -in $plan.candidates.path -or
    ![IO.File]::Exists($selected) -or ![IO.File]::Exists($unselected) -or ![IO.File]::Exists($recent)) {
    throw 'The saved preview did not preserve the files and list exactly both old fixtures.'
}

$row = @($oldRows | Where-Object path -CEQ $selected)
if ($row.Count -ne 1) { throw 'Expected exactly one selected fixture.' }
$blocked = $false
try {
    & (Join-Path $packageRoot 'SmartCleanup.ps1') -Apply -PlanId $plan.planId -Select $row[0].number -Confirm:$false | Out-Null
} catch {
    if ($_.Exception.Message -notlike 'ApplyUnavailable:*') { throw }
    $blocked = $true
}
if (!$blocked -or ![IO.File]::Exists($selected)) { throw 'Standard Apply should be blocked.' }

Import-Module (Join-Path $packageRoot 'lib\Barq.Cleanup.psm1')
$outcome = Invoke-BarqCleanupCandidate $row[0] $fixture $plan.cutoffTicks
if ($outcome -cne 'Removed' -or [IO.File]::Exists($selected) -or ![IO.File]::Exists($unselected) -or ![IO.File]::Exists($recent)) {
    throw 'The scoped cleanup engine did not remove exactly the selected fixture.'
}
$evidence = [ordered]@{
    status='Verified'; normalPreviewButton='Found both old fixtures and excluded the recent fixture'; standardApply='Blocked'
    scopedEngine='Removed only the selected fixture'; scanStatus=$plan.scanStatus; scanLimitReached=$plan.scanLimitReached
}
$evidencePath = Join-Path $run 'verification.json'
$evidence | ConvertTo-Json | Set-Content -LiteralPath $evidencePath -Encoding UTF8
$evidence | ConvertTo-Json
Write-Output "Evidence: $evidencePath"

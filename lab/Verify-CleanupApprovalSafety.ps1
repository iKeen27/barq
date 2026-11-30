#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$labRoot = Get-BarqCleanupGuestRoot
$id = [guid]::NewGuid().ToString('N')
$run = Join-Path $labRoot $id
$temp = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp'
$fixture = Get-BarqCleanupFixtureRoot $temp $id
$outside = Join-Path $run 'Outside'
$control = Join-Path (Split-Path $PSScriptRoot -Parent) 'SmartCleanup.ps1'
foreach ($directory in $fixture,$outside) {
    Assert-BarqCleanupLabDirectory $directory
    $null = [IO.Directory]::CreateDirectory($directory)
}

$candidate = Join-Path $fixture 'remove.tmp'
$external = Join-Path $outside 'remove.tmp'
$old = [datetime]::UtcNow.AddDays(-45)
foreach ($path in $candidate,$external) {
    $stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.WriteByte(42) } finally { $stream.Dispose() }
    [IO.File]::SetCreationTimeUtc($path,$old)
    [IO.File]::SetLastWriteTimeUtc($path,$old)
}
$initialLink = Join-Path $fixture 'locked.tmp'
$null = New-Item -ItemType HardLink -Path $initialLink -Value $external
$preview = & $control -HyperVGuest -NormalTempLab -LabCase $id
$original = [IO.File]::ReadAllBytes($preview.planPath)
$plan = [Text.Encoding]::UTF8.GetString($original) | ConvertFrom-Json
if ($preview.candidates.Count -ne 1 -or $preview.candidates[0].path -cne $candidate -or $initialLink -in $plan.candidates.path) {
    throw 'The preview did not exclude the hard link.'
}
$number = $preview.candidates[0].number
$expectedDigest = (Get-FileHash -LiteralPath $external).Hash

function Assert-ApplyRejected([string]$Digest,[string]$Expected) {
    $failure = $null
    try {
        & $control -Apply -HyperVGuest -NormalTempLab -LabCase $id -PlanId $preview.planId `
            -PreviewHash $Digest -Select $number -Confirm:$false | Out-Null
    } catch { $failure = $_.Exception.Message }
    if ($failure -cne $Expected -or ![IO.File]::Exists($candidate) -or
        (Get-FileHash -LiteralPath $external).Hash -cne $expectedDigest) {
        throw "Expected '$Expected', received '$failure'."
    }
}

[IO.File]::AppendAllText($preview.planPath,' ')
Assert-ApplyRejected $preview.previewHash 'CleanupPreviewChanged'

$past = [datetime]::UtcNow.AddHours(-25)
$plan.createdUtc = $past.ToString('o')
$plan.cutoffTicks = $past.AddDays(-$plan.minimumAgeDays).Ticks
[IO.File]::WriteAllText($preview.planPath,($plan | ConvertTo-Json -Depth 8))
Assert-ApplyRejected (Get-FileHash -LiteralPath $preview.planPath).Hash 'Expired or invalid cleanup preview.'

$redirectedPlan = [Text.Encoding]::UTF8.GetString($original) | ConvertFrom-Json
$redirectedRow = $redirectedPlan.candidates | Where-Object number -EQ $number
$redirectedRow.path = $external
[IO.File]::WriteAllText($preview.planPath,($redirectedPlan | ConvertTo-Json -Depth 8))
Assert-ApplyRejected (Get-FileHash -LiteralPath $preview.planPath).Hash 'OutsideApprovedScope'
[IO.File]::WriteAllBytes($preview.planPath,$original)

$addedLink = Join-Path $outside 'added.tmp'
$null = New-Item -ItemType HardLink -Path $addedLink -Value $candidate
$applied = & $control -Apply -HyperVGuest -NormalTempLab -LabCase $id -PlanId $preview.planId `
    -PreviewHash $preview.previewHash -Select $number -Confirm:$false
if ($applied.removed -ne 0 -or $applied.items[0].status -cne 'ExcludedFile' -or
    ![IO.File]::Exists($candidate) -or ![IO.File]::Exists($addedLink)) { throw 'The engine accepted a file with a new hard link.' }

$parked = "$fixture-parked"
[IO.Directory]::Move($fixture,$parked)
$null = New-Item -ItemType Junction -Path $fixture -Value $outside
Assert-ApplyRejected $preview.previewHash 'Cleanup lab requires ordinary directories.'
if (![IO.File]::Exists((Join-Path $parked 'remove.tmp'))) { throw 'The original fixture is missing after the junction check.' }

$evidence = [ordered]@{
    status='Verified'; modifiedPreview='Rejected'; expiredPreview='Rejected'; outsidePath='Rejected'
    existingHardLink='ExcludedFromPreview'; newHardLink='Preserved'; substitutedJunction='Rejected'
}
$json = $evidence | ConvertTo-Json
$json | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $run 'approval-safety.json')
$json

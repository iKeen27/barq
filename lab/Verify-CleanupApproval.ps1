#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$labRoot = Get-BarqCleanupGuestRoot
$package = Split-Path $PSScriptRoot -Parent
$temp = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp'
$results = @(foreach ($language in 'en','ar') {
    $id = [guid]::NewGuid().ToString('N')
    $root = Get-BarqCleanupFixtureRoot $temp $id
    $run = Join-Path $labRoot $id
    Assert-BarqCleanupLabDirectory $root
    Assert-BarqCleanupLabDirectory $run
    $null = [IO.Directory]::CreateDirectory($root)
    $old = [datetime]::UtcNow.AddDays(-45)
    foreach ($name in (@(Get-BarqCleanupFixtureNames) + 'unlisted.tmp')) {
        $path = Join-Path $root $name
        $stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.WriteByte(42) } finally { $stream.Dispose() }
        [IO.File]::SetCreationTimeUtc($path,$old)
        [IO.File]::SetLastWriteTimeUtc($path,$old)
    }
    Import-Module (Join-Path $package 'lib\Barq.Common.psm1')
    $data = Join-Path $run 'Data'
    Write-BarqLanguage $data $language
    $state = & (Join-Path $package 'Start-Barq.ps1') -DataRoot $data -SmokeDirectory (Join-Path $run 'Screenshots') `
        -SmokeCleanup -CleanupLabCase $id
    if ($state.status -cne 'Verified' -or $state.language -cne $language) { throw 'Approval UI verification failed.' }

    $plans = Join-Path $run 'Plans'
    $planFile = @(Get-ChildItem -LiteralPath $plans -File | Where-Object Name -Match '^[a-f0-9]{32}\.json$')
    if ($planFile.Count -ne 1) { throw 'Expected one real Temp preview.' }
    $plan = [IO.File]::ReadAllText($planFile[0].FullName) | ConvertFrom-Json
    $excluded = Join-Path $root 'unlisted.tmp'
    $row = @($plan.candidates | Where-Object path -CEQ $excluded)
    if ($plan.root -ine $temp -or $row.Count -ne 1) { throw 'Expected an unapproved file in the normal Temp preview.' }
    $digest = (Get-FileHash -LiteralPath $planFile[0].FullName).Hash
    try {
        & (Join-Path $package 'SmartCleanup.ps1') -Apply -HyperVGuest -NormalTempLab -LabCase $id `
            -PlanId $plan.planId -PreviewHash $digest -Select $row[0].number -Confirm:$false | Out-Null
        throw 'Expected unapproved selection to be rejected.'
    } catch {
        if ($_.Exception.Message -cne 'OutsideApprovedScope' -or ![IO.File]::Exists($excluded)) { throw }
    }
    Add-Member -InputObject $state -NotePropertyName unapprovedSelection -NotePropertyValue 'Rejected'
    $state
})
$evidence = Join-Path $labRoot "approval-$([guid]::NewGuid().ToString('N')).json"
$json = $results | ConvertTo-Json -Depth 5
$json | Set-Content -LiteralPath $evidence -Encoding UTF8
$json

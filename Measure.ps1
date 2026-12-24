#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Before','After','Compare')][string]$Action,
    [string]$VisitPath,
    [string]$ConditionsPath,
    [psobject]$Conditions,
    [string]$EvidencePath,
    [string]$DataRoot,
    [ValidatePattern('^[A-Fa-f0-9]{64}$')][string]$ExpectedVisitHash
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Inspect.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Collect.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Report.psm1')
if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
function Assert-VisitUnchanged {
    if ($ExpectedVisitHash -and (Get-FileHash -LiteralPath $VisitPath -Algorithm SHA256).Hash -ne $ExpectedVisitHash) {
        throw 'Visit changed since preview. Reopen the report.'
    }
}

if ($Action -ne 'Before' -and !$VisitPath) { throw 'Select an existing visit.' }
if ($Action -eq 'Before' -and $VisitPath) { throw 'Before creates a new visit.' }
if ($Action -eq 'Compare') {
    Assert-VisitUnchanged
    $visit = Read-BarqVisit $VisitPath
    $visit.comparison = Compare-BarqCapture $visit.before $visit.after
    return [pscustomobject]@{path=$VisitPath; visit=$visit}
}

if ($ConditionsPath) {
    if ($Conditions) { throw 'Provide conditions once.' }
    $Conditions = Read-BarqJsonInput $ConditionsPath
}
$conditions = ConvertTo-BarqConditions $Conditions
$evidence = ConvertTo-BarqEvidence $(if ($EvidencePath) { Read-BarqJsonInput $EvidencePath })
$lock = $null
try {
    if ($Action -eq 'After') {
        $VisitPath = [IO.Path]::GetFullPath($VisitPath)
        $lockPath = Join-Path ([IO.Path]::GetDirectoryName($VisitPath)) '.barq-visit.lock'
        $lock = [IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        Assert-VisitUnchanged
        $visit = Read-BarqVisit $VisitPath
        if ($null -ne $visit.after) { throw 'This visit already has an After capture.' }
        $intendedTweak = Get-BarqProperty $visit.before.conditions 'intendedTweak'
        $conditions.intendedTweak = if ($intendedTweak) { $intendedTweak } else { 'Unspecified' }
    } else {
        $visitId = [guid]::NewGuid().ToString()
        $visit = [pscustomobject]@{schemaVersion=1; kind='BarqMeasure'; visitId=$visitId; before=$null; after=$null; comparison=$null}
        $directory = Join-Path (Join-Path $DataRoot 'Visits') $visitId
        $VisitPath = Join-Path $directory 'Barq-Measure.json'
    }
    $inspect = Get-BarqInspect
    $gameMode = try { & (Join-Path $PSScriptRoot 'GameMode.ps1') -Action ReadPreference } catch { 'Unknown' }
    $graphics = try { & (Join-Path $PSScriptRoot 'FortniteGraphics.ps1') -Action ReadPreference } catch { 'Unknown' }
    $recording = try { (& (Join-Path $PSScriptRoot 'BackgroundRecording.ps1') -Action Inspect).preference } catch { 'Unknown' }
    $xbox = try { & (Join-Path $PSScriptRoot 'XboxStartup.ps1') -Action Inspect } catch { @{state='XboxStartupUnknown'; version=$null} }
    $capturedUtc = [datetime]::UtcNow.ToString('o')
    $capture = Invoke-BarqCollect $conditions $inspect $DataRoot
    $capture.capturedUtc = $capturedUtc
    $capture.conditions = $conditions
    $capture.inspect = $inspect
    $capture.savedTweaks = @{
        gameMode=$gameMode; fortniteGpuPreference=$graphics; backgroundRecording=$recording
        xboxStartupState=$xbox.state; xboxAppVersion=$xbox.version
    }
    if ($conditions.intendedTweak -ceq 'Hags') {
        Import-Module (Join-Path $PSScriptRoot 'lib\Barq.HagsTracking.psm1')
        $capture.savedTweaks.hagsState = 'Unknown'
        try {
            $observation = & (Join-Path $PSScriptRoot 'Hags.ps1') -DataRoot $DataRoot
            $hags = Get-BarqHagsMeasureEvidence $observation $visit.visitId
            if ($hags) { foreach ($key in $hags.Keys) { $capture.savedTweaks[$key] = $hags[$key] } }
        } catch {
            Write-BarqError $DataRoot 'MeasureHags' $_.Exception
        }
    }
    $capture.evidence = $evidence
    $capture.summary = Get-BarqSummary $capture
    if ($Action -eq 'Before') {
        $visit.before = $capture
        $null = [IO.Directory]::CreateDirectory($directory)
    } else { $visit.after = $capture }
    $visit.comparison = Compare-BarqCapture $visit.before $visit.after
    $guard = if ($ExpectedVisitHash -and $Action -eq 'After') { { Assert-VisitUnchanged } }
    Write-BarqVisit $visit $VisitPath -Replace:($Action -eq 'After') -BeforeCommit $guard
    [pscustomobject]@{path=$VisitPath; visit=$visit}
} catch {
    Write-BarqError $DataRoot $Action $_.Exception
    throw
} finally { if ($lock) { $lock.Dispose() } }

#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$QualificationPath)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$qualification = Get-Item -LiteralPath $QualificationPath
if ($qualification.Name -cne 'Qualification.json') { throw 'Select the full qualification record.' }
$record = [IO.File]::ReadAllText($qualification.FullName) | ConvertFrom-Json
$archive = Join-Path $qualification.DirectoryName 'Barq-Measure.zip'
if ($record.status -cne 'Passed' -or $record.packageSha256 -cnotmatch '^[A-F0-9]{64}$' -or
    [IO.Path]::GetFullPath([string]$record.package) -ine $archive) { throw 'The record does not qualify this archive.' }

$dist = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'dist')).FullName
$release = Join-Path $dist 'Barq-Measure.zip'
$suffix = [guid]::NewGuid().ToString('N')
$stage = Join-Path $dist "Barq-Pending-$suffix.tmp"
$prior = Join-Path $dist "Barq-Previous-$suffix.zip"
$failed = Join-Path $dist "Barq-FailedPromotion-$suffix.zip"
$originalHash = $null

$source = [IO.File]::Open($archive,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $candidateHash = [BitConverter]::ToString($sha.ComputeHash($source)).Replace('-','') }
    finally { $sha.Dispose() }
    if ($candidateHash -cne $record.packageSha256) { throw 'Candidate bytes do not match the qualification hash.' }
    $source.Position = 0
    $output = [IO.File]::Open($stage,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $source.CopyTo($output); $output.Flush($true) } finally { $output.Dispose() }
    if ((Get-FileHash -LiteralPath $stage).Hash -cne $candidateHash) { throw 'Staged bytes do not match the qualification hash.' }
    if ([IO.File]::Exists($release)) {
        $originalHash = (Get-FileHash -LiteralPath $release).Hash
        [IO.File]::Replace($stage,$release,$prior)
    } else { [IO.File]::Move($stage,$release) }
    try {
        if ((Get-FileHash -LiteralPath $release).Hash -cne $candidateHash) { throw 'Promoted ZIP failed verification.' }
        if ($originalHash -and (Get-FileHash -LiteralPath $prior).Hash -cne $originalHash) {
            throw 'The previous ZIP changed during promotion.'
        }
    } catch {
        if ([IO.File]::Exists($prior)) { [IO.File]::Replace($prior,$release,$failed) }
        else { [IO.File]::Move($release,$failed) }
        throw
    }
} finally {
    $source.Dispose()
    if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
}

[pscustomobject]@{status='Promoted'; package=$release; sha256=$candidateHash
    qualification=$qualification.FullName; previousPackage=$(if ($originalHash) {$prior}); previousSha256=$originalHash}

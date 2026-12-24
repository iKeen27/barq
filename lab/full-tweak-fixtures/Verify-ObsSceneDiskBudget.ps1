#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$package = Split-Path $PSScriptRoot -Parent
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('ObsDiskBudget-' + [guid]::NewGuid().ToString('N')))).FullName
$testEntry = Join-Path $work 'ObsSceneCollection.ps1'
$library = [IO.Directory]::CreateDirectory((Join-Path $work 'lib')).FullName
Copy-Item -LiteralPath (Join-Path $package 'lib\Barq.Common.psm1') -Destination $library
$source = Join-Path $work 'Sample.json'
$media = Join-Path $work 'image.png'
[IO.File]::WriteAllText($media,'sample image bytes')
[IO.File]::WriteAllText($source,'{"name":"Sample","sources":[{"id":"scene","name":"Intro","settings":{"items":[{"name":"First"},{"name":"Second"}]}},{"id":"image_source","name":"First","settings":{"file":"image.png"}},{"id":"image_source","name":"Second","settings":{"file":"image.png"}}]}')

$body = [IO.File]::ReadAllText((Join-Path $package 'ObsSceneCollection.ps1'))
$marker = '$sourceItem = Get-Item -LiteralPath $Source'
$copyDeclaration = 'function Copy-ObsSceneMedia('
$position = $body.IndexOf($marker,[StringComparison]::Ordinal)
if ($position -lt 0 -or $body.LastIndexOf($marker,[StringComparison]::Ordinal) -ne $position -or
    !$body.Contains($copyDeclaration)) { throw 'Cannot isolate OBS disk and copy probes.' }
$body = $body.Replace($copyDeclaration,'function Copy-PreparedObsSceneMedia(')
$position = $body.IndexOf($marker,[StringComparison]::Ordinal)
$adapters = @'
function Get-ObsSceneAvailableBytes([string]$Directory) {
    if ($Directory -cne $fixture.destination) { throw 'Unexpected space query directory.' }
    $fixture.space
}
function Resolve-ObsMedia([string]$File,[string]$BaseDirectory,[string[]]$Extensions) {
    if ($File -cne 'image.png' -or '.png' -cnotin $Extensions) { throw 'Unexpected fixture asset.' }
    $item = Get-Item -LiteralPath (Join-Path $BaseDirectory $File)
    [pscustomobject]@{FullName=$item.FullName; Length=$(if ($fixture.large) {[long]15GB} else {$item.Length})
        LastWriteTimeUtc=$item.LastWriteTimeUtc}
}
function Copy-ObsSceneMedia($Asset,[string]$Destination,$StagedFiles) {
    if ($fixture.large) { throw 'A size-only fixture must not enter the copy loop.' }
    if ($fixture.failSecond -and $StagedFiles.Count -eq 1) {
        [IO.File]::WriteAllText($Destination,'simulated partial file')
        $StagedFiles.Add($Destination)
        throw [IO.IOException]::new('Fixture destination full.',-2147024784)
    }
    Copy-PreparedObsSceneMedia $Asset $Destination $StagedFiles
}
'@
$body = $body.Insert($position,$adapters + [Environment]::NewLine)
[IO.File]::WriteAllText($testEntry,$body)

$dataRoot = Join-Path $work 'Data'
$destination = Join-Path $dataRoot 'OBS\SceneImports'
$fixture = @{destination=$destination; space=[uint64]40GB; large=$true; failSecond=$false}
$large = & $testEntry -Source $source -DataRoot $dataRoot
if ($large.assetCount -ne 2 -or $large.requiredBytes -le [decimal]30GB -or [IO.Directory]::Exists($dataRoot)) {
    throw 'Preview missed the repeated large media size or wrote to the import destination.'
}
$fixture.large = $false
$fixture.space = [uint64]0
$low = & $testEntry -Source $source -DataRoot $dataRoot
if ($low.status -cne 'ObsSceneBlocked' -or $low.issues[0].code -cne 'ObsSceneSpaceLow' -or $low.availableBytes -ne 0) {
    throw 'Insufficient initial space was not reported.'
}
$fixture.space = $null
$unknown = & $testEntry -Source $source -DataRoot $dataRoot
if ($unknown.issues[0].code -cne 'ObsSceneSpaceUnknown') { throw 'Unreadable and insufficient space were conflated.' }
$fixture.space = [uint64]1GB
$preview = & $testEntry -Source $source -DataRoot $dataRoot
$existing = & $testEntry -Action Prepare -Source $source -Expected $preview.selection -DataRoot $dataRoot
$length = (Get-Item -LiteralPath $media).Length
if ($existing.status -cne 'ObsScenePrepared' -or $existing.requiredBytes -ne (2 * $length + (Get-Item -LiteralPath $existing.path).Length) -or
    $existing.requiredBytes -ne $preview.requiredBytes) { throw 'The budget did not match the two media copies and generated JSON.' }
$before = (Get-FileHash -LiteralPath $existing.path).Hash
$mediaBefore = (Get-FileHash -LiteralPath $media).Hash
$fixture.space = [uint64]0
$recheck = & $testEntry -Action Prepare -Source $source -Expected $preview.selection -DataRoot $dataRoot
if ($recheck.issues[0].code -cne 'ObsSceneSpaceLow') { throw 'Prepare bypassed the latest space reading.' }
$fixture.space = [uint64]1GB
$fixture.failSecond = $true
$blocked = & $testEntry -Action Prepare -Source $source -Expected $preview.selection -DataRoot $dataRoot
if ($blocked.issues[0].code -cne 'ObsSceneDiskFull' -or $blocked.path -or
    @(Get-ChildItem -LiteralPath $destination -Force).Count -ne 1 -or
    (Get-FileHash -LiteralPath $existing.path).Hash -cne $before -or
    (Get-FileHash -LiteralPath $media).Hash -cne $mediaBefore) {
    throw 'Disk exhaustion did not isolate the failed import.'
}
[pscustomobject]@{fixture='Verified'; repeatedMedia=$true; midCopyExhaustion='simulated'; nativeFreeSpaceProbe=$false}

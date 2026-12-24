#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Preview','Prepare')][string]$Action = 'Preview',
    [Parameter(Mandatory)][string]$Source,
    [string]$Expected,
    [string]$DataRoot
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')

function Copy-ObsScalars ($From,$To,[string[]]$Names) {
    foreach ($key in $Names) {
        $value = Get-BarqProperty $From $key
        if ($value -is [bool] -or $value -is [int] -or $value -is [long] -or $value -is [double]) {
            $To[$key] = $value
        }
    }
}

function Copy-ObsVector ($From,$To,[string]$Name) {
    $pair = @{}
    Copy-ObsScalars (Get-BarqProperty $From $Name) $pair @('x','y')
    if ($pair.Count -eq 2) { $To[$Name] = $pair }
}

function Resolve-ObsMedia([string]$File,[string]$BaseDirectory,[string[]]$Extensions) {
    if (!$File -or $File -match '^[\\/]') { return }
    if ($File -match '^[A-Za-z]:[\\/]') {
        if ($File.Substring(2).Contains(':')) { return }
        $path = [IO.Path]::GetFullPath($File)
    } else {
        if ($File.Contains(':')) { return }
        $path = [IO.Path]::GetFullPath((Join-Path $BaseDirectory $File))
        if (!$path.StartsWith($BaseDirectory.TrimEnd('\') + '\',[StringComparison]::OrdinalIgnoreCase)) { return }
    }
    if ([IO.Path]::GetExtension($path) -notin $Extensions -or
        [IO.DriveInfo]::new([IO.Path]::GetPathRoot($path)).DriveType -notin 'Fixed','Removable' -or
        ![IO.File]::Exists($path)) { return }
    Get-Item -LiteralPath $path
}

function Get-ObsSceneAvailableBytes([string]$Directory) {
    $candidate = [IO.DirectoryInfo]::new($Directory)
    while ($candidate) {
        try { $item = Get-Item -LiteralPath $candidate.FullName -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] { $candidate = $candidate.Parent; continue }
        catch { return }
        if (!$item.PSIsContainer) { return }
        break
    }
    if (!$candidate) { return }
    if (!('Barq.SceneImportDisk' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Barq {
    public static class SceneImportDisk {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, EntryPoint = "GetDiskFreeSpaceExW", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetDiskFreeSpaceEx(string directory, out ulong available, out ulong total, out ulong free);
    }
}
'@
    }
    $available = $total = $free = [uint64]0
    if ([Barq.SceneImportDisk]::GetDiskFreeSpaceEx(($candidate.FullName.TrimEnd('\') + '\'),[ref]$available,[ref]$total,[ref]$free)) {
        $available
    }
}

function Copy-ObsSceneMedia($Asset,[string]$Destination,$StagedFiles) {
    $read = [IO.File]::Open($Asset.file,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($read.Length -ne $Asset.bytes -or [IO.File]::GetLastWriteTimeUtc($Asset.file).Ticks -ne $Asset.touched) {
            throw 'A media file changed after preview.'
        }
        $write = [IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {
            $StagedFiles.Add($Destination)
            $read.CopyTo($write)
            $write.Flush($true)
        } finally { $write.Dispose() }
    } finally { $read.Dispose() }
}

$sourceItem = Get-Item -LiteralPath $Source
if ($sourceItem.PSIsContainer -or $sourceItem.Extension -ine '.json' -or $sourceItem.Length -gt 2097152) {
    throw 'Select an OBS scene collection JSON export up to 2 MiB.'
}
$raw = [IO.File]::ReadAllText($sourceItem.FullName)
$export = ConvertFrom-Json -InputObject $raw
$inputs = @(Get-BarqProperty $export 'sources')
if (!$inputs.Count -or $inputs.Count -gt 250 -or !$export.name) { throw 'Invalid or oversized OBS collection export.' }
$issues = [Collections.Generic.List[object]]::new()
$assets = [Collections.Generic.List[object]]::new()
$sources = [ordered]@{}
if (@(Get-BarqProperty $export 'groups').Count -or @(Get-BarqProperty $export 'canvases').Count) {
    $issues.Add([pscustomobject]@{code='ObsSceneGroups'; detail=''})
}
$version = Get-BarqProperty $export 'version'
if ($null -eq $version) { $version = 0 }
if (($version -isnot [int] -and $version -isnot [long]) -or $version -notin 0,1,2) {
    $issues.Add([pscustomobject]@{code='ObsSceneVersion'; detail=''})
}
foreach ($entry in $inputs) {
    if ($entry.name -isnot [string] -or !$entry.name.Trim() -or $entry.name.Length -gt 200 -or $sources.Contains($entry.name)) {
        throw 'Invalid or duplicate OBS source name.'
    }
    $type = [string]$entry.id
    if ($type -notin 'scene','color_source','image_source','ffmpeg_source') {
        $issues.Add([pscustomobject]@{code='ObsSceneSourceType'; detail=$type})
        continue
    }
    if (@(Get-BarqProperty $entry 'filters').Count) {
        $issues.Add([pscustomobject]@{code='ObsSceneFilters'; detail=$entry.name})
    }
    $settings = @{}
    $projected = [ordered]@{name=$entry.name; id=$type; settings=$settings}
    if ($type -eq 'color_source') {
        if ($entry.versioned_id -ceq 'color_source_v3') { $projected.versioned_id = 'color_source_v3' }
        Copy-ObsScalars $entry.settings $settings @('width','height','color')
    }
    if ($type -in 'image_source','ffmpeg_source') {
        $extensions = @('.png','.jpg','.jpeg','.bmp','.gif','.webp')
        $key = 'file'
        if ($type -eq 'ffmpeg_source') {
            if ($entry.settings.is_local_file -eq $false -or $entry.settings.input) {
                $issues.Add([pscustomobject]@{code='ObsSceneNetwork'; detail=$entry.name})
                continue
            }
            $key = 'local_file'
            $extensions = @('.mp4','.mov','.mkv','.avi','.webm','.mp3','.aac','.ogg','.wav')
            $settings.is_local_file = $true
            Copy-ObsScalars $entry.settings $settings @('looping','restart_on_activate','clear_on_media_end','speed_percent')
            Copy-ObsScalars $entry $projected @('volume','muted','mixers')
        }
        $file = Resolve-ObsMedia (Get-BarqProperty $entry.settings $key) $sourceItem.DirectoryName $extensions
        if (!$file) {
            $issues.Add([pscustomobject]@{code='ObsSceneMissing'; detail=$entry.name})
        } else {
            $assets.Add([pscustomobject]@{file=$file.FullName; bytes=$file.Length; touched=$file.LastWriteTimeUtc.Ticks; key=$key; settings=$settings})
        }
    }
    $sources[$entry.name] = $projected
}

$scenes = @($sources.Values | Where-Object { $_.id -eq 'scene' })
if (!$scenes.Count) { throw 'No scene was found in the export.' }
foreach ($entry in $inputs | Where-Object id -EQ 'scene') {
    $items = @(
        foreach ($item in (Get-BarqProperty $entry.settings 'items')) {
            if ($item.name -isnot [string] -or !$sources.Contains($item.name) -or $sources[$item.name].id -eq 'scene') {
                $issues.Add([pscustomobject]@{code='ObsSceneReference'; detail=$entry.name})
                continue
            }
            $clean = @{name=$sources[$item.name].name}
            Copy-ObsScalars $item $clean @('visible','locked','rot','align','id','bounds_type','bounds_align',
                'bounds_crop','crop_left','crop_top','crop_right','crop_bottom')
            foreach ($key in 'pos','scale','bounds','pos_rel','scale_rel','bounds_rel','scale_ref') { Copy-ObsVector $item $clean $key }
            $clean
        }
    )
    $sources[$entry.name].settings.items = $items
    Copy-ObsScalars $entry.settings $sources[$entry.name].settings @('id_counter','custom_size','cx','cy')
}

$sha = [Security.Cryptography.SHA256]::Create()
try {
    $assetState = @($assets | Select-Object file,bytes,touched | ConvertTo-Json -Compress) -join ''
    $selection = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$raw\$assetState")))
} finally { $sha.Dispose() }
$result = [ordered]@{status='ObsScenePreviewed'; selection=$selection; sceneCount=$scenes.Count; assetCount=$assets.Count;
    issues=$issues.ToArray(); requiredBytes=$null; availableBytes=$null; name=$null; path=$null}
if ($Action -eq 'Prepare' -and ($issues.Count -or $selection -cne $Expected)) {
    throw 'The scene collection is blocked or changed after preview.'
}
if ($issues.Count) {
    $result.status = 'ObsSceneBlocked'
    return [pscustomobject]$result
}

if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
$root = [IO.Path]::GetFullPath((Join-Path $DataRoot 'OBS\SceneImports'))
$id = [guid]::NewGuid().ToString('N')
$name = 'Barq Scenes ' + $id
$destination = Join-Path $root $name
$stage = Join-Path $root ('.stage-' + $id)
$sceneFile = "$name.json"
$number = 0
$mediaBytes = [decimal]0
foreach ($asset in $assets) {
    $number++
    $file = 'Asset {0}{1}' -f $number,[IO.Path]::GetExtension($asset.file)
    $asset | Add-Member -NotePropertyName copyName -NotePropertyValue $file
    $asset.settings[$asset.key] = (Join-Path $destination $file).Replace('\','/')
    $mediaBytes += [decimal]$asset.bytes
}
$orderedScenes = @(
    foreach ($orderedScene in (Get-BarqProperty $export 'scene_order')) {
        if ($orderedScene.name -is [string] -and $sources.Contains($orderedScene.name) -and $sources[$orderedScene.name].id -eq 'scene') {
            $sources[$orderedScene.name].name
        }
    }
    $scenes.name
) | Select-Object -Unique
$collection = [ordered]@{name=$name; version=$version; sources=@($sources.Values);
    scene_order=@($orderedScenes | ForEach-Object { @{name=$_} }); current_scene=$scenes[0].name; current_program_scene=$scenes[0].name}
foreach ($key in 'resolution','migration_resolution') { Copy-ObsVector $export $collection $key }
foreach ($key in 'current_scene','current_program_scene') {
    $value = Get-BarqProperty $export $key
    if ($value -is [string] -and $sources.Contains($value) -and $sources[$value].id -eq 'scene') {
        $collection[$key] = $sources[$value].name
    }
}
$jsonBytes = [Text.UTF8Encoding]::new($false).GetBytes(($collection | ConvertTo-Json -Depth 20))
$result.requiredBytes = $mediaBytes + $jsonBytes.Length

function Update-ObsSceneSpace {
    $result.availableBytes = Get-ObsSceneAvailableBytes $root
    if ($null -eq $result.availableBytes) { return 'ObsSceneSpaceUnknown' }
    if ([decimal]$result.availableBytes -lt $result.requiredBytes) { return 'ObsSceneSpaceLow' }
}

$spaceIssue = Update-ObsSceneSpace
if ($spaceIssue) {
    $result.status = 'ObsSceneBlocked'
    $result.issues = @([pscustomobject]@{code=$spaceIssue;detail=''})
}
if ($Action -eq 'Preview' -or $spaceIssue) { return [pscustomobject]$result }

$stageCreated = $false
$stagedFiles = [Collections.Generic.List[string]]::new()
try {
    if (![IO.Directory]::Exists($root)) {
        $null = [IO.Directory]::CreateDirectory($root)
        $spaceIssue = Update-ObsSceneSpace
        if ($spaceIssue) {
            $result.status = 'ObsSceneBlocked'
            $result.issues = @([pscustomobject]@{code=$spaceIssue;detail=''})
            return [pscustomobject]$result
        }
    }
    if ([IO.Directory]::Exists($stage)) { throw 'The staging directory already exists.' }
    $null = [IO.Directory]::CreateDirectory($stage)
    $stageCreated = $true
    foreach ($asset in $assets) {
        Copy-ObsSceneMedia $asset (Join-Path $stage $asset.copyName) $stagedFiles
    }
    $manifest = Join-Path $stage $sceneFile
    $write = [IO.File]::Open($manifest,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
        $stagedFiles.Add($manifest)
        $write.Write($jsonBytes,0,$jsonBytes.Length)
        $write.Flush($true)
    } finally { $write.Dispose() }
    [IO.Directory]::Move($stage,$destination)
    $stageCreated = $false
} catch {
    $cause = $_.Exception.GetBaseException()
    if ($cause -isnot [IO.IOException] -or ($cause.HResult -band 65535) -notin 39,112) { throw }
    $result.availableBytes = Get-ObsSceneAvailableBytes $root
    $result.status = 'ObsSceneBlocked'
    $result.issues = @([pscustomobject]@{code='ObsSceneDiskFull';detail=''})
    return [pscustomobject]$result
} finally {
    if ($stageCreated -and [IO.Directory]::Exists($stage)) {
        foreach ($file in $stagedFiles) { [IO.File]::Delete($file) }
        [IO.Directory]::Delete($stage)
    }
}
$result.status = 'ObsScenePrepared'
$result.name = $name
$result.path = Join-Path $destination $sceneFile
[pscustomobject]$result

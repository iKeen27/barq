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
    issues=$issues.ToArray(); name=$null; path=$null}
if ($issues.Count) { $result.status = 'ObsSceneBlocked' }
if ($Action -eq 'Preview') { return [pscustomobject]$result }
if ($issues.Count -or $selection -cne $Expected) { throw 'The scene collection is blocked or changed after preview.' }

if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }
$root = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'OBS\SceneImports')).FullName
$id = [guid]::NewGuid().ToString('N')
$name = 'Barq Scenes ' + $id
$destination = Join-Path $root $name
$stage = [IO.Directory]::CreateDirectory((Join-Path $root ('.stage-' + $id))).FullName
$sceneFile = "$name.json"
try {
    $number = 0
    foreach ($asset in $assets) {
        $number++
        $file = 'Asset {0}{1}' -f $number,[IO.Path]::GetExtension($asset.file)
        $read = [IO.File]::Open($asset.file,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        try {
            if ($read.Length -ne $asset.bytes -or [IO.File]::GetLastWriteTimeUtc($asset.file).Ticks -ne $asset.touched) {
                throw 'A media file changed after preview.'
            }
            $write = [IO.File]::Open((Join-Path $stage $file),[IO.FileMode]::CreateNew)
            try { $read.CopyTo($write) } finally { $write.Dispose() }
        } finally { $read.Dispose() }
        $asset.settings[$asset.key] = (Join-Path $destination $file).Replace('\','/')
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
    [IO.File]::WriteAllText((Join-Path $stage $sceneFile),($collection | ConvertTo-Json -Depth 20),[Text.UTF8Encoding]::new($false))
    [IO.Directory]::Move($stage,$destination)
} finally {
    if ([IO.Directory]::Exists($stage)) {
        foreach ($file in [IO.Directory]::EnumerateFiles($stage)) { [IO.File]::Delete($file) }
        [IO.Directory]::Delete($stage)
    }
}
$result.status = 'ObsScenePrepared'
$result.name = $name
$result.path = Join-Path $destination $sceneFile
[pscustomobject]$result

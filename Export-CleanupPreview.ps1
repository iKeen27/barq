#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$destination = [IO.Path]::GetFullPath($Path)
if ([IO.Path]::GetExtension($destination) -ine '.zip') { throw 'Choose a ZIP filename for the cleanup preview.' }
if ([IO.File]::Exists($destination)) { throw 'Choose a new cleanup preview ZIP filename.' }
$files = [ordered]@{
    'Start-CleanupPreview.cmd'='cleanup-preview/Start-CleanupPreview.cmd'
    'Start-CleanupPreview.ps1'='cleanup-preview/Start-CleanupPreview.ps1'
    'lib/Barq.Cleanup.psm1'='lib/Barq.Cleanup.psm1'
    'lib/Barq.CleanupNative.cs'='lib/Barq.CleanupNative.cs'
    'lib/Barq.CustomerCleanup.psm1'='lib/Barq.CustomerCleanup.psm1'
    'lib/Barq.Common.psm1'='lib/Barq.Common.psm1'
}
$localeFiles = [ordered]@{}
foreach ($language in 'en','ar') {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "ui/$language.json")) | ConvertFrom-Json
    $locale = [ordered]@{}
    foreach ($label in $source.PSObject.Properties | Where-Object Name -CLike 'CleanupHelper*') {
        $locale[$label.Name] = $label.Value
    }
    if (!$locale.Count) { throw "Missing cleanup preview locale: $language." }
    $localeFiles["ui/$language.json"] = $locale
}
if (Compare-Object @($localeFiles['ui/en.json'].Keys) @($localeFiles['ui/ar.json'].Keys)) {
    throw 'Cleanup preview locales have different keys.'
}
Add-Type -AssemblyName System.IO.Compression.FileSystem,System.IO.Compression
$temporary = "$destination.$([guid]::NewGuid().ToString('N')).tmp"
try {
    $archive = [IO.Compression.ZipFile]::Open($temporary,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($entry in $files.Keys) {
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,(Join-Path $PSScriptRoot $files[$entry]),$entry)
        }
        foreach ($entry in $localeFiles.Keys) {
            $stream = $archive.CreateEntry($entry).Open()
            try {
                $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($localeFiles[$entry] | ConvertTo-Json -Compress))
                $stream.Write($bytes,0,$bytes.Length)
            } finally { $stream.Dispose() }
        }
    } finally { $archive.Dispose() }
    [IO.File]::Move($temporary,$destination)
} finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
[pscustomobject]@{status='CleanupHelperExported'; path=$destination}

#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Preview','Prepare')][string]$Action = 'Preview',
    [Parameter(Mandatory)][string]$Source,
    [string]$Expected,
    [string]$DataRoot
)

$ErrorActionPreference = 'Stop'
if ([IO.Path]::GetFileName($Source) -ine 'basic.ini') { throw 'Select the basic.ini from an OBS profile export.' }
$stream = [IO.File]::Open($Source,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
$settings = @{}
$section = ''
try {
    if ($stream.Length -gt 262144) { throw 'OBS profile INI exceeds the supported size.' }
    $reader = [IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$true)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -match '^\s*\[([^\]]+)\]\s*$') { $section = $Matches[1]; continue }
            if ($section -notin 'Output','SimpleOutput' -or $line -notmatch '^\s*([A-Za-z0-9]+)\s*=\s*(.*?)\s*$') { continue }
            $key = "$section.$($Matches[1])"
            if ($key -notin 'Output.Mode','SimpleOutput.RecFormat2','SimpleOutput.RecFormat','SimpleOutput.RecQuality','SimpleOutput.RecEncoder') { continue }
            if ($settings.ContainsKey($key)) { throw 'OBS profile has a duplicate recording setting.' }
            $settings[$key] = $Matches[2]
        }
    } finally { $reader.Dispose() }
} finally { $stream.Dispose() }

$format = $settings['SimpleOutput.RecFormat2']
if (!$settings.ContainsKey('SimpleOutput.RecFormat2')) { $format = $settings['SimpleOutput.RecFormat'] }
$quality = $settings['SimpleOutput.RecQuality']
$encoder = $settings['SimpleOutput.RecEncoder']
$supported = $settings['Output.Mode'] -ceq 'Simple' -and $format -cin 'mkv','mp4','mov' -and
    $quality -cin 'Small','HQ' -and $encoder -cin 'x264','x264_lowcpu','nvenc'
if (!$supported) {
    if ($Action -eq 'Prepare') { throw 'The OBS recording settings are unsupported or changed after preview.' }
    return [pscustomobject]@{status='ObsUnsupported'}
}
$selection = "$format/$quality/$encoder"
$result = [ordered]@{status='ObsPreviewed'; selection=$selection; format=$format; quality=$quality; encoder=$encoder; path=$null; name=$null}
if ($Action -eq 'Preview') { return [pscustomobject]$result }
if ($selection -cne $Expected) { throw 'The OBS recording settings changed after preview.' }

if (!$DataRoot) {
    Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
    $DataRoot = Get-BarqDataRoot
}
$root = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'OBS\ProfileImports')).FullName
$id = [guid]::NewGuid().ToString('N')
$name = 'Barq Recording ' + $id
$destination = Join-Path $root $name
$stage = Join-Path $root ('.stage-' + $id)
$null = [IO.Directory]::CreateDirectory($stage)
$ini = Join-Path $stage 'basic.ini'
try {
    $lines = '[General]',"Name=$name",'','[Output]','Mode=Simple','','[SimpleOutput]',
        "RecFormat2=$format","RecQuality=$quality","RecEncoder=$encoder"
    [IO.File]::WriteAllLines($ini,$lines,[Text.UTF8Encoding]::new($false))
    [IO.Directory]::Move($stage,$destination)
} finally {
    if ([IO.Directory]::Exists($stage)) {
        [IO.File]::Delete($ini)
        [IO.Directory]::Delete($stage)
    }
}
$result.status = 'ObsPrepared'
$result.path = $destination
$result.name = $name
[pscustomobject]$result

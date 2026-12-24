#requires -Version 5.1
# Run only in the disconnected Phase 5 guest, outside the customer ZIP.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[0-9A-F]{64}$')][string]$ExpectedHash)
$ErrorActionPreference='Stop'
if ((Get-CimInstance Win32_ComputerSystem).Model -ne 'Virtual Machine' -or
    @(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) { throw 'Offline Hyper-V guest required.' }
$dir='C:\BarqPhase5'
$w=Join-Path $dir 'package\windows'
if ((Get-FileHash -LiteralPath "$dir\candidate.zip").Hash -cne $ExpectedHash) { throw 'Unexpected archive.' }
$stage=Join-Path $dir ('media-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $stage
$worker=$w+'\DesktopVisit.ps1'
$profile=$stage+'\basic.ini'
Set-Content $profile @('[Output]','Mode=Simple','[SimpleOutput]','RecFormat=mkv','RecQuality=Small','RecEncoder=x264') -Encoding ASCII
$preview=& $worker -Action Profile -Source $profile | ConvertFrom-Json
$copy=& $worker -Action Profile -Source $profile -Expected $preview.selection | ConvertFrom-Json
$scene=$stage+'\scene.json'
@{name='Example';sources=@(@{id='scene';name='Intro';settings=@{items=@(@{name='Image';visible=$true})}},@{id='image_source';name='Image';settings=@{file='image.png'}})} | ConvertTo-Json -Depth 8 | Set-Content $scene -Encoding ASCII
$missing=(& $worker -Action Scenes -Source $scene | ConvertFrom-Json).status
Add-Type -AssemblyName System.Drawing
$image=[Drawing.Bitmap]::new(10,10)
$image.Save(($stage+'\image.png'),[Drawing.Imaging.ImageFormat]::Png)
$image.Dispose()
$preview=& $worker -Action Scenes -Source $scene | ConvertFrom-Json
$collection=& $worker -Action Scenes -Source $scene -Expected $preview.selection | ConvertFrom-Json
if ($missing -ne 'ObsSceneBlocked' -or $copy.status -ne 'ObsPrepared' -or $collection.status -ne 'ObsScenePrepared') {
    throw 'Unexpected preparation outcome.'
}
$digest=(Get-FileHash -LiteralPath "$stage\image.png").Hash
Rename-Item -LiteralPath $stage -NewName ((Split-Path -Leaf $stage)+'-offline')
$export=[IO.File]::ReadAllText($collection.path) | ConvertFrom-Json
$asset=@($export.sources | Where-Object id -eq 'image_source')
if ($asset.Count -ne 1 -or (Get-FileHash -LiteralPath $asset[0].settings.file).Hash -cne $digest -or
    !(Test-Path -LiteralPath "$($copy.path)\basic.ini")) { throw 'The independent export is incomplete.' }
[pscustomobject]@{Missing=$missing;Profile=$copy.status;Scene=$collection.status;ProfileExists=(Test-Path ($copy.path+'\basic.ini'));SceneExists=(Test-Path $collection.path);ObsInstalled=(Test-Path 'C:\Program Files\obs-studio\bin\64bit\obs64.exe');PowerShell7=(Test-Path 'C:\Program Files\PowerShell\7\pwsh.exe')}

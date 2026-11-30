#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EverythingExecutable)

$ErrorActionPreference = 'Stop'
$hash = (Get-FileHash -LiteralPath $EverythingExecutable -Algorithm SHA256).Hash
if ($hash -cne '4C994DA9C376CE264FB4F0B8A46D76ABAD3CE160D0CB8AA85883867EBC725FD4') {
    throw 'Use the verified Everything 1.5.0.1424b x64 English portable executable.'
}
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$name = 'GuestKit-' + [guid]::NewGuid().ToString('N')
$directory = [IO.Directory]::CreateDirectory((Join-Path $root $name))
foreach ($file in 'Invoke-EverythingStartupLab.ps1','StartupAppGuestGuard.ps1','EverythingStartupControl.ps1') {
    [IO.File]::Copy((Join-Path $PSScriptRoot $file),(Join-Path $directory.FullName $file),$false)
}
[IO.File]::Copy((Get-Item -LiteralPath $EverythingExecutable).FullName,(Join-Path $directory.FullName 'Everything.exe'),$false)
$archive = Join-Path $root ($name + '.zip')
Compress-Archive -LiteralPath @(
    (Join-Path $directory.FullName 'Invoke-EverythingStartupLab.ps1'),
    (Join-Path $directory.FullName 'StartupAppGuestGuard.ps1'),
    (Join-Path $directory.FullName 'EverythingStartupControl.ps1'),
    (Join-Path $directory.FullName 'Everything.exe')
) -DestinationPath $archive
Get-Item -LiteralPath $archive

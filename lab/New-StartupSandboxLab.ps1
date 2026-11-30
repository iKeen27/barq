#requires -Version 5.1
[CmdletBinding()]
param([string]$OutputDirectory,[string]$EverythingExecutable)

$ErrorActionPreference = 'Stop'
if (!$OutputDirectory) {
    $verification = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification'
    $OutputDirectory = Join-Path $verification ('startup-sandbox-' + [guid]::NewGuid().ToString('N'))
}
$root = [IO.Path]::GetFullPath($OutputDirectory)
if ([IO.Directory]::Exists($root) -or [IO.File]::Exists($root)) { throw 'Choose a new output directory.' }
$inputDirectory = [IO.Directory]::CreateDirectory((Join-Path $root 'Input')).FullName
$resultDirectory = [IO.Directory]::CreateDirectory((Join-Path $root 'Results')).FullName
$runner = 'C:\BarqLabInput\Invoke-StartupSandboxLab.ps1'
$guestResults = 'C:\BarqLabResults'
$files = @('StartupRecovery.ps1','Invoke-StartupSandboxLab.ps1','Write-StartupMarker.ps1')
if ($EverythingExecutable) {
    if ((Get-FileHash -LiteralPath $EverythingExecutable).Hash -cne '4C994DA9C376CE264FB4F0B8A46D76ABAD3CE160D0CB8AA85883867EBC725FD4') {
        throw 'Use the verified Everything 1.5.0.1424b x64 English portable executable.'
    }
    [IO.File]::Copy([IO.Path]::GetFullPath($EverythingExecutable),(Join-Path $inputDirectory 'Everything.exe'),$false)
    $runner = 'C:\BarqLabInput\Invoke-EverythingStartupLab.ps1'
    $guestResults = 'C:\BarqStartupAppResults'
    $files = @('EverythingStartupControl.ps1','Invoke-EverythingStartupLab.ps1','StartupAppGuestGuard.ps1')
}
foreach ($name in $files) {
    [IO.File]::Copy((Join-Path $PSScriptRoot $name),(Join-Path $inputDirectory $name),$false)
}
$source = [Security.SecurityElement]::Escape($inputDirectory)
$results = [Security.SecurityElement]::Escape($resultDirectory)
$config = Join-Path $root 'Barq-StartupLab.wsb'
[IO.File]::WriteAllText($config,@"
<Configuration>
  <Networking>Disable</Networking>
  <vGPU>Disable</vGPU>
  <ClipboardRedirection>Disable</ClipboardRedirection>
  <MappedFolders>
    <MappedFolder>
      <HostFolder>$source</HostFolder>
      <SandboxFolder>C:\BarqLabInput</SandboxFolder>
      <ReadOnly>true</ReadOnly>
    </MappedFolder>
    <MappedFolder>
      <HostFolder>$results</HostFolder>
      <SandboxFolder>$guestResults</SandboxFolder>
      <ReadOnly>false</ReadOnly>
    </MappedFolder>
  </MappedFolders>
  <LogonCommand>
    <Command>cmd.exe /d /s /c "powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner &gt; $guestResults\launcher.log 2&gt;&amp;1"</Command>
  </LogonCommand>
</Configuration>
"@)
Get-Item -LiteralPath $config

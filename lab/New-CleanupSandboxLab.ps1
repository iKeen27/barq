#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$run = Join-Path (Join-Path $repo '.verification') ('cleanup-' + [guid]::NewGuid().ToString('N'))
$source = [IO.Directory]::CreateDirectory((Join-Path $run 'Input')).FullName
$results = [IO.Directory]::CreateDirectory((Join-Path $run 'Results')).FullName
$lib = [IO.Directory]::CreateDirectory((Join-Path $source 'lib')).FullName
Copy-Item -LiteralPath (Join-Path $repo 'SmartCleanup.ps1'),(Join-Path $PSScriptRoot 'Verify-SmartCleanup.ps1') -Destination $source
foreach ($file in 'Barq.Cleanup.psm1','Barq.CleanupNative.cs','Barq.Common.psm1') {
    Copy-Item -LiteralPath (Join-Path (Join-Path $repo 'lib') $file) -Destination $lib
}
$xmlSource = [Security.SecurityElement]::Escape($source)
$xmlResults = [Security.SecurityElement]::Escape($results)
$config = Join-Path $run 'Barq-CleanupLab.wsb'
[IO.File]::WriteAllText($config,@"
<Configuration>
  <Networking>Disable</Networking>
  <vGPU>Disable</vGPU>
  <ClipboardRedirection>Disable</ClipboardRedirection>
  <MappedFolders>
    <MappedFolder><HostFolder>$xmlSource</HostFolder><SandboxFolder>C:\BarqCleanupInput</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$xmlResults</HostFolder><SandboxFolder>C:\BarqCleanupResults</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
  </MappedFolders>
  <LogonCommand>
    <Command>cmd.exe /d /s /c "echo started &gt; C:\BarqCleanupResults\launcher.txt &amp; powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\BarqCleanupInput\Verify-SmartCleanup.ps1 &gt; C:\BarqCleanupResults\harness.log 2&gt;&amp;1"</Command>
  </LogonCommand>
</Configuration>
"@)
Get-Item -LiteralPath $config

#requires -Version 5.1
# Installs real programs, so it runs on a disposable GitHub Actions runner only.
# The list mixes apps that need an administrator with one that installs without. Every row must come back verified,
# and the administrator part must have travelled through one elevated process.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Run this only on a disposable GitHub Actions runner.' }
$root = Split-Path $PSScriptRoot -Parent
$catalog = Join-Path $root 'WingetCatalog.ps1'
Import-Module (Join-Path $root 'lib\Barq.WinGetRuns.psm1')
$ids = 'voidtools.Everything','CrystalDewWorld.CrystalDiskInfo','Rufus.Rufus'
$known = (& $catalog).id
foreach ($id in $ids) { if ($id -cnotin $known) { throw "Pick a catalog app instead of $id." } }
$data = Join-Path $env:RUNNER_TEMP ('barq-' + [guid]::NewGuid().ToString('N'))
$receipt = New-BarqWinGetRun $data InstallBatch $ids $null
$null = & (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $catalog -Action InstallBatch -BatchIds ($ids -join ',') -ReceiptPath $receipt | Out-Host
$run = Read-BarqWinGetRun $receipt $known
$run.rows | Format-Table id,outcome,operationCode,installed | Out-Host
$key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Barq\InstallRun')
if (!$key) { throw 'The elevated part never reported.' }
$names = @($key.GetValueNames() | Where-Object { !$_.StartsWith('#') } | Sort-Object)
if (($names -join ',') -cne (($ids[0,1] | Sort-Object) -join ',')) { throw "Unexpected elevated packages: $names" }
if ($run.status -ne 'Completed' -or @($run.rows | Where-Object outcome -NE 'Verified').Count) { throw 'Not every app was verified.' }
'PASS: two apps installed through one administrator approval and one without it.'

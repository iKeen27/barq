$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$root = [IO.Directory]::CreateDirectory((Join-Path (Split-Path $package -Parent) ('cleanup-helper-' + [guid]::NewGuid().ToString('N')))).FullName
$source = [IO.Directory]::CreateDirectory((Join-Path $root 'Barq Source')).FullName
$customer = [IO.Directory]::CreateDirectory((Join-Path $root 'Standalone customer copy')).FullName
foreach ($name in 'Export-CleanupPreview.ps1','cleanup-preview/Start-CleanupPreview.cmd','cleanup-preview/Start-CleanupPreview.ps1',
    'lib/Barq.Cleanup.psm1','lib/Barq.CleanupNative.cs','lib/Barq.CustomerCleanup.psm1','lib/Barq.Common.psm1','ui/en.json','ui/ar.json') {
    $destination = Join-Path $source $name
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
    Copy-Item -LiteralPath (Join-Path $package $name) -Destination $destination
}
$exporter = Join-Path $source 'Export-CleanupPreview.ps1'
$zip = Join-Path $customer 'Barq-CleanupPreview.zip'
if ((& $exporter -Path $zip).status -cne 'CleanupHelperExported') { throw 'Standalone export did not report success.' }
$hash = (Get-FileHash -LiteralPath $zip).Hash
$overwriteRejected = $false
try { $null = & $exporter -Path $zip } catch { $overwriteRejected = $true }
if (!$overwriteRejected -or $hash -cne (Get-FileHash -LiteralPath $zip).Hash) { throw 'The existing export was overwritten.' }
[IO.Directory]::Move($source,(Join-Path $root 'Moved Barq Source'))
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $expected = 'Start-CleanupPreview.cmd','Start-CleanupPreview.ps1','lib/Barq.Cleanup.psm1',
        'lib/Barq.CleanupNative.cs','lib/Barq.CustomerCleanup.psm1','lib/Barq.Common.psm1','ui/en.json','ui/ar.json'
    if (Compare-Object $expected @($archive.Entries | ForEach-Object FullName) -CaseSensitive) {
        throw 'Unexpected files in standalone cleanup ZIP.'
    }
} finally { $archive.Dispose() }
Expand-Archive -LiteralPath $zip -DestinationPath $customer
$helper = Join-Path $customer 'Start-CleanupPreview.ps1'
$settings = & $helper -Action StorageSense -WhatIf
if ($settings.uri -cne 'ms-settings:storagepolicies' -or $settings.opened) { throw 'Storage Sense launch target was not verified safely.' }
$applyRejected = $false
try { $null = & $helper -Action Apply } catch { $applyRejected = $true }
if (!$applyRejected) { throw 'The preview helper accepted a cleanup action.' }

$temp = [IO.Directory]::CreateDirectory((Join-Path $root 'Isolated Temp')).FullName
$old = Join-Path $temp 'old.log'
$recent = Join-Path $temp 'recent.tmp'
$document = Join-Path $temp 'keep.docx'
[IO.File]::WriteAllText($old,'old temporary fixture')
[IO.File]::WriteAllText($recent,'recent temporary fixture')
[IO.File]::WriteAllText($document,'document fixture')
foreach ($file in $old,$document) {
    [IO.File]::SetCreationTimeUtc($file,[DateTime]::UtcNow.AddDays(-40))
    [IO.File]::SetLastWriteTimeUtc($file,[DateTime]::UtcNow.AddDays(-40))
}
$body = [IO.File]::ReadAllText($helper)
$scope = '$root = Resolve-BarqCleanupRoot (Join-Path $profilePath ''Temp'')'
if ([regex]::Matches($body,[regex]::Escape($scope)).Count -ne 1) { throw 'Cannot isolate the standalone scan to its fixture.' }
$fixture = Join-Path $customer 'CleanupPreview.Fixture.ps1'
[IO.File]::WriteAllText($fixture,$body.Replace($scope,('$root = Resolve-BarqCleanupRoot ''{0}''' -f $temp.Replace("'","''"))))
$prior = @(Get-FileHash -LiteralPath $old,$recent,$document | ForEach-Object Hash)
$preview = & $fixture -Action Preview -MinimumAgeDays 30
$after = @(Get-FileHash -LiteralPath $old,$recent,$document | ForEach-Object Hash)
if ($preview.status -cne 'Complete' -or $preview.count -ne 1 -or $preview.sample.Count -ne 1 -or
    $preview.sample[0].relativePath -cne 'old.log' -or $preview.logicalBytes -ne [IO.FileInfo]::new($old).Length -or
    ($prior -join ',') -cne ($after -join ',')) { throw 'Standalone preview changed files or reported unexpected candidates.' }

[pscustomobject]@{fixture='Verified'; standaloneAfterMove=$true; storageSenseTarget=$settings.uri
    previewReadOnly=$true; existingExportProtected=$true; hostSettingsOpened=$false}

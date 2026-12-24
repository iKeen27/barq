$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$work = [IO.Directory]::CreateDirectory((Join-Path (Split-Path $package -Parent) ('customer-cleanup-' + [guid]::NewGuid().ToString('N')))).FullName
$root = [IO.Directory]::CreateDirectory((Join-Path $work 'Fixture Temp')).FullName
$downloads = [IO.Directory]::CreateDirectory((Join-Path $work 'Fixture Downloads')).FullName
$cloud = [IO.Directory]::CreateDirectory((Join-Path $work 'Fixture Cloud')).FullName
$customer = [IO.Directory]::CreateDirectory((Join-Path $work 'Extracted customer helper')).FullName
$zip = Join-Path $work 'Barq-CleanupPreview.zip'
$null = & (Join-Path $package 'Export-CleanupPreview.ps1') -Path $zip
Expand-Archive -LiteralPath $zip -DestinationPath $customer
$entry = Join-Path $customer 'lib\Barq.CustomerCleanup.psm1'
$folders = Join-Path $work 'Protected.txt'
[IO.File]::WriteAllLines($folders,@($downloads,$cloud))
$source = [IO.File]::ReadAllText($entry)
$start = $source.IndexOf('function Get-BarqCustomerTemp {')
$end = if ($start -ge 0) { $source.IndexOf('function Assert-BarqCustomerCleanupScope(',$start) } else { -1 }
if ($start -lt 0 -or $end -le $start) { throw 'Cannot isolate the customer cleanup root and protected scopes.' }
$adapter = @'
function Get-BarqCustomerTemp { Resolve-BarqCleanupRoot '<ROOT>' }
function Read-BarqProtectedCleanupFolders { [IO.File]::ReadAllLines('<PROTECTED>') }
function Test-BarqCustomerCleanupElevated { $false }
'@
$adapter = $adapter.Replace('<ROOT>',$root.Replace("'","''")).Replace('<PROTECTED>',$folders.Replace("'","''"))
[IO.File]::WriteAllText($entry,($source.Substring(0,$start) + $adapter + [Environment]::NewLine + $source.Substring($end)))
Import-Module $entry

function New-OldFixture([string]$Directory,[string]$Name) {
    $path = Join-Path $Directory $Name
    [IO.File]::WriteAllText($path,'Disposable cleanup fixture')
    [IO.File]::SetCreationTimeUtc($path,[DateTime]::UtcNow.AddDays(-40))
    [IO.File]::SetLastWriteTimeUtc($path,[DateTime]::UtcNow.AddDays(-40))
    return $path
}
$victim = New-OldFixture $root 'selected.log'
$changed = New-OldFixture $root 'changed.tmp'
$locked = New-OldFixture $root 'locked.tmp'
$unselected = New-OldFixture $root 'unselected.tmp'
$download = New-OldFixture $downloads 'download.tmp'
$cloudFile = New-OldFixture $cloud 'cloud.tmp'
$sourceLink = New-OldFixture $root 'linked.tmp'
$hardLink = Join-Path $root 'alias.tmp'
$null = New-Item -ItemType HardLink -Path $hardLink -Target $sourceLink
$setup = [IO.Directory]::CreateDirectory((Join-Path $root 'Installer')).FullName
$excluded = New-OldFixture $setup 'setup.exe'
$document = New-OldFixture $root 'attachment.docx'
$recent = Join-Path $root 'recent.log'
[IO.File]::WriteAllText($recent,'Recent')
$review = New-BarqCustomerCleanupReview -MinimumAgeDays 30
if (!$review.canRemove -or $review.count -ne 4 -or @($review.plan.candidates | Where-Object path -in $sourceLink,$hardLink).Count) {
    throw 'An eligible file or a protected hard link was reported incorrectly.'
}
$selection = @($review.plan.candidates | Where-Object path -in $victim,$changed,$locked | ForEach-Object number)

$redirected = [IO.Directory]::CreateDirectory((Join-Path $root 'Redirected Downloads')).FullName
[IO.File]::WriteAllLines($folders,@($redirected,$cloud))
$blocked = $false
try { $null = Invoke-BarqCustomerCleanup -Plan $review.plan -Select $selection -Confirm:$false } catch { $blocked = $true }
if (!$blocked -or ![IO.File]::Exists($victim)) { throw 'Redirected Downloads scope was accepted.' }
[IO.File]::WriteAllLines($folders,@($downloads,$cloud,$redirected))
if ((New-BarqCustomerCleanupReview -MinimumAgeDays 30).canRemove) { throw 'A protected cloud root inside Temp was accepted.' }
[IO.File]::WriteAllLines($folders,@($downloads,$cloud))

$originalDate = $review.plan.createdUtc
$review.plan.createdUtc = [DateTime]::UtcNow.AddDays(-2).ToString('o')
$expired = $false
try { $null = Invoke-BarqCustomerCleanup -Plan $review.plan -Select $selection -Confirm:$false } catch { $expired = $true }
if (!$expired -or ![IO.File]::Exists($victim)) { throw 'An expired preview was accepted.' }
$review.plan.createdUtc = $originalDate

$cancel = [Threading.CancellationTokenSource]::new()
try {
    $cancel.Cancel()
    $cancelled = Invoke-BarqCustomerCleanup -Plan $review.plan -Select $selection -CancellationToken $cancel.Token -Confirm:$false
    if (@($cancelled.items | Where-Object status -CNE 'Cancelled').Count -or ![IO.File]::Exists($victim)) {
        throw 'Cancelled files were not preserved.'
    }
} finally { $cancel.Dispose() }
$null = Invoke-BarqCustomerCleanup -Plan $review.plan -Select $selection -WhatIf
if (![IO.File]::Exists($victim)) { throw 'WhatIf removed an approved file.' }

[IO.File]::AppendAllText($changed,' changed after preview')
$hold = [IO.File]::Open($locked,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try { $result = Invoke-BarqCustomerCleanup -Plan $review.plan -Select $selection -Confirm:$false }
finally { $hold.Dispose() }
if ($result.removed -ne 1 -or [IO.File]::Exists($victim) -or
    ($result.items | Where-Object relativePath -CEQ 'changed.tmp').status -cne 'ChangedSincePreview' -or
    ($result.items | Where-Object relativePath -CEQ 'locked.tmp').status -cne 'Locked') {
    throw 'The partial result removed or misreported a protected fixture.'
}
foreach ($path in $changed,$locked,$unselected,$excluded,$document,$recent,$download,$cloudFile,$sourceLink,$hardLink) {
    if (![IO.File]::Exists($path)) { throw 'A file outside the verified removal was changed.' }
}
[pscustomobject]@{fixture='Verified'; exportedModule=$true; linkedFilesExcluded=$true; expiredPreviewBlocked=$true;
    protectedFoldersBlocked=$true; cancellationPreservedFiles=$true; partialOutcomesVerified=$true; actualCustomerFilesTouched=$false}

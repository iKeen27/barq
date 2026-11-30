#requires -Version 5.1
# Run in the smoke branch of Start-CleanupLab.ps1 using only the lab's generated fixtures.
param([switch]$ApprovedPreview)
if (!$ApprovedPreview) {
    $ui.Preview.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
}
if (!$session.preview -or $ui.Apply.IsEnabled -or $ui.Rows.Children.Count -ne 4) { throw 'Preview UI check failed.' }
$preview = $session.preview
$locked = Join-Path $session.root 'locked.tmp'
$replaced = Join-Path $session.root 'replaced.tmp'
$keep = Join-Path $session.root 'keep.tmp'
$remove = Join-Path $session.root 'remove.tmp'
$creation = [IO.File]::GetCreationTimeUtc($replaced)
$write = [IO.File]::GetLastWriteTimeUtc($replaced)
[IO.File]::Move($replaced,(Join-Path $session.root 'original.bin'))
[IO.File]::WriteAllBytes($replaced,[byte[]]@(42))
[IO.File]::SetCreationTimeUtc($replaced,$creation)
[IO.File]::SetLastWriteTimeUtc($replaced,$write)
foreach ($row in $ui.Rows.Children) {
    $row.IsChecked = ($row.Content -notlike 'keep.tmp *')
}
if (!$ui.Apply.IsEnabled) { throw 'Selection did not enable apply.' }
$handle = [IO.File]::Open($locked,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try { $ui.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) }
finally { $handle.Dispose() }
if (!$session.result -or $session.result.removed -ne 1 -or $session.result.removedLogicalBytes -ne 1 -or
    [IO.File]::Exists($remove) -or ![IO.File]::Exists($keep) -or ![IO.File]::Exists($locked) -or ![IO.File]::Exists($replaced) -or
    $ui.Apply.IsEnabled -or $ui.StatusText.Text -cne ($strings.Result -f 1,1)) { throw 'Apply UI check failed.' }
$statuses = @{}
foreach ($item in $session.result.items) {
    $candidate = $preview.candidates | Where-Object number -EQ $item.number
    $statuses[[IO.Path]::GetFileName($candidate.path)] = $item.status
}
if ($statuses['remove.tmp'] -cne 'Removed' -or $statuses['locked.tmp'] -cne 'Locked' -or
    $statuses['replaced.tmp'] -cne 'ChangedSincePreview' -or $statuses.ContainsKey('keep.tmp')) { throw 'Per-file status check failed.' }
$labels = @($ui.Rows.Children | ForEach-Object Text)
if (('remove.tmp - ' + $strings.Removed) -cnotin $labels -or ('locked.tmp - ' + $strings.Locked) -cnotin $labels) {
    throw 'Rendered file outcome labels do not match the selected language.'
}
if ($ApprovedPreview) {
    return [pscustomobject]@{ status='Verified'; language=$Language; mixedResult=$statuses; entryPoint='Preview cleanup' }
}

$ui.Preview.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
if (!$session.preview) { throw 'Second preview UI check failed.' }
$modified = $session.preview.planPath
[IO.File]::AppendAllText($modified,' ')
$ui.Rows.Children[0].IsChecked = $true
$ui.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
if ($ui.StatusText.Text -cne $strings.PreviewChanged -or $session.result -or
    @(Get-ChildItem -LiteralPath $session.root -Filter '*.tmp' -File).Count -ne 4) { throw 'Modified preview UI check failed.' }
[pscustomobject]@{ status='Verified'; language=$Language; mixedResult=$statuses; modifiedPreview='Rejected' }

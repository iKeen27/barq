#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Cleanup.psm1')

function Get-BarqCustomerTemp {
    Resolve-BarqCleanupRoot (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp')
}

function Read-BarqProtectedCleanupFolders {
    $downloads = Get-BarqDownloadsPath
    if (!$downloads) { throw 'Downloads folder is unknown.' }
    $downloads
    $registered = [Windows.Storage.Provider.StorageProviderSyncRootManager,Windows.Storage,ContentType=WindowsRuntime]::GetCurrentSyncRoots()
    foreach ($syncRoot in $registered) {
        if (!$syncRoot.Path -or !$syncRoot.Path.Path) { throw 'A registered sync root could not be verified.' }
        $syncRoot.Path.Path
    }
    foreach ($path in $env:OneDrive,$env:OneDriveConsumer,$env:OneDriveCommercial) { if ($path) { $path } }
}

function Test-BarqCustomerCleanupElevated {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { return ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
    finally { $identity.Dispose() }
}

function Assert-BarqCustomerCleanupScope([string]$Root) {
    if (Test-BarqCustomerCleanupElevated) { throw 'Customer cleanup requires an unelevated Windows session.' }
    for ($dir = $Root; $dir; $dir = [IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw 'Temp is redirected.' }
    }
    foreach ($folder in @(Read-BarqProtectedCleanupFolders)) {
        $protected = Resolve-BarqCleanupProtectedFolder $folder
        if ($Root -ieq $protected -or $Root.StartsWith($protected + '\',[StringComparison]::OrdinalIgnoreCase) -or
            $protected.StartsWith($Root + '\',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'Temp overlaps Downloads or a cloud sync folder.'
        }
    }
}

function New-BarqCustomerCleanupReview {
    [CmdletBinding()]
    param([ValidateRange(14,365)][int]$MinimumAgeDays=14)
    $ErrorActionPreference = 'Stop'
    $root = Get-BarqCustomerTemp
    $plan = New-BarqCleanupPlan $root $MinimumAgeDays
    $stats = Get-BarqCleanupPreviewStats $plan
    $canRemove = $false
    try { Assert-BarqCustomerCleanupScope $root; $canRemove = $true } catch {}
    [pscustomobject]@{plan=$plan; status=$plan.scanStatus; count=$stats.count; logicalBytes=$stats.logicalBytes;
        minimumAgeDays=$MinimumAgeDays; canRemove=$canRemove}
}

function Invoke-BarqCustomerCleanup {
    [CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
    param(
        [Parameter(Mandatory)]$Plan,
        [Parameter(Mandatory)][ValidateCount(1,10000)][int[]]$Select,
        [Threading.CancellationToken]$CancellationToken=[Threading.CancellationToken]::None
    )
    $ErrorActionPreference = 'Stop'
    $root = Get-BarqCustomerTemp
    if ($Plan.planId -cnotmatch '^[a-f0-9]{32}$') { throw 'Preview the current Temp folder first.' }
    Assert-BarqCleanupPlanFresh $Plan $root $Plan.planId
    Assert-BarqCustomerCleanupScope $root
    $ids = [Collections.Generic.HashSet[int]]::new()
    foreach ($number in $Select) {
        if ($number -lt 1 -or !$ids.Add($number)) { throw 'Choose unique files from the current preview.' }
    }
    $selected = @($Plan.candidates | Where-Object { $ids.Contains($_.number) })
    if ($selected.Count -ne $ids.Count) {
        throw 'The selection does not match the current preview.'
    }
    $selectedIds = [Collections.Generic.HashSet[int]]::new()
    $selectedPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in $selected) {
        if (!$selectedIds.Add($file.number) -or !$selectedPaths.Add($file.path)) {
            throw 'The selection does not match the current preview.'
        }
    }
    if (!$PSCmdlet.ShouldProcess("$($ids.Count) selected files in the current account's Temp folder",'Permanently delete')) { return }
    $rows = @(foreach ($file in $selected) {
        $status = if ($CancellationToken.IsCancellationRequested) { 'Cancelled' }
            else { Invoke-BarqCleanupCandidate $file $root $Plan.cutoffTicks }
        $relative = if ($file.path.StartsWith($root + '\',[StringComparison]::OrdinalIgnoreCase)) {
            $file.path.Substring($root.Length + 1)
        } else { [IO.Path]::GetFileName($file.path) }
        [pscustomobject]@{number=$file.number; relativePath=$relative; status=$status
            logicalBytes=$(if ($status -eq 'Removed') {[long]$file.bytes} else {0L})}
    })
    $removed = @($rows | Where-Object status -CEQ 'Removed')
    $removedBytes = 0L
    foreach ($row in $removed) { $removedBytes += $row.logicalBytes }
    [pscustomobject]@{items=$rows; removed=$removed.Count; logicalBytes=$removedBytes}
}

Export-ModuleMember -Function New-BarqCustomerCleanupReview,Invoke-BarqCustomerCleanup

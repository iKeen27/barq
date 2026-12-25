#requires -Version 5.1
param([Parameter(Mandatory)][ValidateSet('linksLoad','linksSave','linksRemove','linksOpen','visitReceipt')][string]$Action)
$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
$root = Get-BarqDataRoot
$request = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([Console]::In.ReadToEnd())) | ConvertFrom-Json

function Invoke-Links {
    Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Links.psm1')
    $list = Read-BarqLinks $root
    if ($Action -eq 'linksLoad') { return $list }
    if ($request.revision -cne $list.revision) { return @{status='LinkConflict'} }
    $fields = $request.fields
    if ($fields[0] -cnotmatch '^(-1|[0-9]{1,7})$') { throw 'Invalid index' }
    $index = [int]$fields[0]
    if ($index -ge $list.items.Count -or ($index -lt 0 -and $Action -ne 'linksSave')) { throw 'Missing link' }
    if ($Action -eq 'linksOpen') { return @{url=$list.items[$index].url} }
    $items = [Collections.Generic.List[object]]::new()
    foreach ($link in $list.items) { $items.Add($link) }
    if ($Action -eq 'linksRemove') { $items.RemoveAt($index) }
    else {
        if ($fields.Count -ne 3) { throw 'Invalid link' }
        try { $entry = ConvertTo-BarqLink $fields[1] $fields[2] }
        catch { return @{status='LinkInvalid'} }
        if ($index -lt 0) { $items.Add($entry) } else { $items[$index] = $entry }
    }
    Write-BarqLinks $root $list.revision $items.ToArray()
}

function Get-ActivitySections($resources) {
    $features = 'Net35','Net4','HyperV','Media','Play','Nfs','Sandbox','Wsl','VmPlatform'
    $updates = 'Defer','Default','Disable','Cache','UpdateRepair'
    $setup = 'F8On','F8Off','F8Restore','Daily','DailyRestore','Ssh','SshRestore','Ntp','NtpRestore','FeatureRestore','ProfileAdd','ProfileRemove'
    $codes = @{Verified='WingetOutcomeVerified';Cancelled='TweakCancelled';Restart='ReceiptRestart';Unchanged='ReceiptUnchanged'}
    $other = @{
        UpdateOn=@('UpdateModeOn',@{Changed='WingetOutcomeVerified'})
        UpdateSafe=@('UpdateModeSafe',@{Changed='WingetOutcomeVerified'})
        UpdateOff=@('UpdateModeOff',@{Changed='WingetOutcomeVerified'})
        UpdateOriginal=@('UpdateModeOriginal',@{Changed='WingetOutcomeVerified'})
        Cleanup=@('CleanSpaceTitle',@{Cleaned='ReceiptCleaned'})
        Startup=@('StartupAppsTitle',@{Changed='WingetOutcomeVerified'})
        Profile=@('ObsProfiles',@{ObsPrepared='ObsPrepared'})
        Scenes=@('ObsScenes',@{ObsScenePrepared='ObsScenePrepared'})
    }
    $repairs = @{Fixed='ReceiptRepairRan';RestartNeeded='ReceiptRestart';Opened='ReceiptRepairOpened'}
    foreach ($name in 'NetRenew','NetReset','Sound','Printer','UpdateReset','Search','Clock','Store','Installer') { $other['Fix'+$name] = @(('Fix'+$name),$repairs) }
    $groups = [ordered]@{ReceiptSetup=@();UpdatesTab=@();MaintenanceTab=@();ReceiptPresets=@()}
    foreach ($event in $request.activity) {
        $ids = @($event.ids)
        if (!$ids.Count -or $ids.Count -gt 9 -or @($ids | Where-Object { $_ -isnot [string] }).Count) { continue }
        $id = $ids[0]
        $status = $event.status
        if ($status -isnot [string]) { $status = 'Unknown' }
        $result = $null
        $group = 'ReceiptSetup'
        # Keep the feature selection together. The worker reports one exit code for the entire batch.
        if (!@($ids | Where-Object { $_ -cnotin $features }).Count -or
            ($ids.Count -eq 1 -and ($id -cin $setup -or $id -cin $updates))) {
            if ($id -cin $updates) { $group = 'UpdatesTab' }
            $label = ($ids | ForEach-Object { $resources.("Sys"+$_) }) -join ' + '
            if ($status -cin $codes.Keys) { $result = $codes[$status] }
            if ($id -ceq 'SshRestore' -and $status -ceq 'SshReview') { $result = 'SysSshReview' }
            if ($id -cin 'Cache','UpdateRepair' -and $status -ceq 'ServiceReview') { $result = 'SysServiceReview' }
            if ($id -ceq 'Cache' -and $status -ceq 'CachePartial') { $result = 'SysCachePartial' }
            if ($id -cin 'ProfileAdd','ProfileRemove' -and $status -cin 'Unsupported','Conflict') { $result = 'Receipt'+$status }
        } elseif ($ids.Count -eq 1 -and $id -cin $other.Keys) {
            $group = if ($id -cin 'Profile','Scenes') { 'ReceiptPresets' } elseif ($id -clike 'Update*') { 'UpdatesTab' } else { 'MaintenanceTab' }
            $label = $resources.($other[$id][0])
            $allowed = $other[$id][1]
            if ($status -cin $allowed.Keys) { $result = $allowed[$status] }
        } elseif ($ids.Count -eq 1 -and $id -cin 'RepairWindows','WindowsIntegrity','ScanWindowsImage','DiskScan') {
            $group = 'MaintenanceTab'
            $label = $resources.$id
            if ($status -ceq ($id+'Started') -or $status -ceq ($id+'Cancelled')) { $result = $status }
        } else { continue }
        if (!$result) { $result = 'VisitReceiptUnverified' }
        if (!$label -or !$resources.$result) { throw 'Missing activity text' }
        $groups[$group] += ,@($label,$resources.$result)
    }
    foreach ($name in $groups.Keys) {
        if ($groups[$name].Count) {
            @{name=$name; columns=@('VisitReceiptItem','VisitReceiptResult'); rows=$groups[$name]}
        }
    }
}

function New-Receipt {
    Import-Module (Join-Path $PSScriptRoot 'lib\Barq.VisitReceipt.psm1')
    $lang = $request.language
    if ($lang -cnotin 'ar','en') { throw 'Invalid language' }
    $resources = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "ui\$lang.json")) | ConvertFrom-Json
    $catalog = (& (Join-Path $PSScriptRoot 'DesktopTweaks.ps1') -Action Catalog) | ConvertFrom-Json
    $attempts = @(foreach ($run in $request.runs) {
        if ($run.file -cnotmatch '^\d{21}-[a-f0-9]{32}\.json$') { throw 'Invalid run' }
        @{path=(Join-Path $root "WinGetRuns\$($run.file)"); action=$run.action; targets=$run.targets}
    })
    $latest = @{}
    $verified = @{}
    foreach ($event in $request.outcomes) {
        if ($event.id -cnotin $catalog.Id) { continue }
        $latest[$event.id] = $event.status
        if (Test-BarqVisitVerifiedTweak $event.status) { $verified[$event.id] = $event.status }
    }
    $follow = @(Get-BarqFullTweakFollowUp $root $root)
    foreach ($entry in $catalog) {
        if ($entry.Engine -eq 'ShellPreference' -and [IO.File]::Exists((Join-Path $root "ShellRecovery\$($entry.Id)\Original.bin"))) {
            $follow += [pscustomobject]@{target=$entry.Id}
        }
    }
    $inputs = @{
        Language=$lang; Resources=$resources; TweakCatalog=$catalog
        PackageCatalog=@(& (Join-Path $PSScriptRoot 'WingetCatalog.ps1') -Action Catalog)
        WinGetAttempts=$attempts; TweakResults=$latest; VerifiedTweaks=$verified
        SelectedTweaks=$request.selected; FollowUp=$follow
    }
    $css = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'paper.css'))
    New-BarqVisitReceiptHtml @inputs -Contact ([string]$request.contact) -DesktopStyle $css -Measurements $request.measurements -ActivitySections @(Get-ActivitySections $resources)
}

$result = if ($Action -eq 'visitReceipt') { New-Receipt } else { Invoke-Links }
ConvertTo-Json -InputObject $result -Depth 5 -Compress

#requires -Version 5.1
Set-StrictMode -Version 2

function Save-BarqWinGetRun([string]$Path,$Run) {
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($Run | ConvertTo-Json -Depth 5 -Compress))
    if ($bytes.Length -gt 16384) { throw 'WinGet result exceeds 16 KiB.' }
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temporary,$Path) }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}

function New-BarqWinGetRun([string]$DataRoot,[string]$Action,[string[]]$Targets,$Previous) {
    $folder = [IO.Directory]::CreateDirectory((Join-Path $DataRoot 'WinGetRuns')).FullName
    $id = [guid]::NewGuid().ToString('N')
    $stamp = [DateTime]::UtcNow.ToString('yyyyMMddHHmmssfffffff',[Globalization.CultureInfo]::InvariantCulture)
    $path = Join-Path $folder "$stamp-$id.json"
    $ids = if ($Previous) { @($Previous.rows | ForEach-Object id) } else { $Targets }
    $rows = @(foreach ($packageId in $ids) {
        if ($packageId -in $Targets) {
            @{id=$packageId; outcome='Pending'; operationCode=$null; listCode=$null; installed='Unknown'}
        } else { $Previous.rows | Where-Object id -CEQ $packageId }
    })
    $run = @{kind='BarqWinGetRun'; version=1; id=$id; action=$Action; retry=[bool]$Previous; targets=@($Targets)
        status='Queued'; workerId=$null; workerStarted=$null; rows=$rows}
    Save-BarqWinGetRun $path $run
    return $path
}

function Read-BarqWinGetRun([string]$Path,[string[]]$CatalogIds) {
    $filename = [IO.Path]::GetFileName($Path)
    if ($filename -cmatch '^\d{21}-([a-f0-9]{32})\.json$') { $id = $Matches[1] }
    else { throw 'Invalid WinGet result filename.' }
    $stream = [IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        if ($stream.Length -gt 16384) { throw 'WinGet result exceeds 16 KiB.' }
        $reader = [IO.StreamReader]::new($stream)
        try { $run = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
    if ($run.kind -cne 'BarqWinGetRun' -or $run.version -ne 1 -or $run.id -cne $id -or
        $run.action -cnotin 'Check','Install','InstallBatch','Uninstall' -or $run.retry -isnot [bool] -or
        $run.status -cnotin 'Queued','Running','Completed','Cancelled','Blocked' -or
        $run.rows -isnot [array] -or !$run.rows.Count -or $run.rows.Count -gt $CatalogIds.Count -or
        $run.targets -isnot [array] -or !$run.targets.Count) { throw 'Unexpected WinGet result format.' }
    $ids = @($run.rows | ForEach-Object id)
    if (@($ids | Where-Object { $_ -isnot [string] -or $_ -cnotin $CatalogIds }).Count -or
        @($ids | Sort-Object -Unique).Count -ne $ids.Count -or
        @($run.targets | Where-Object { $_ -isnot [string] -or $_ -cnotin $ids }).Count -or
        @($run.targets | Sort-Object -Unique).Count -ne $run.targets.Count -or
        ($run.action -ne 'InstallBatch' -and $run.targets.Count -ne 1)) { throw 'Unexpected WinGet result package selection.' }
    foreach ($row in $run.rows) {
        if ($row.outcome -cnotin 'Pending','Working','Verified','AlreadySatisfied','Checked','Unknown','Failed','Cancelled','RestartRequired' -or
            $row.installed -cnotin 'Unknown','Installed','Absent' -or
            ($null -ne $row.operationCode -and $row.operationCode -isnot [int] -and $row.operationCode -isnot [long]) -or
            ($null -ne $row.listCode -and $row.listCode -isnot [int] -and $row.listCode -isnot [long])) { throw 'Unexpected WinGet result row.' }
    }
    return $run
}

function Get-BarqLatestWinGetRun([string]$DataRoot) {
    Get-ChildItem -LiteralPath (Join-Path $DataRoot 'WinGetRuns') -File -Filter '*.json' -ErrorAction SilentlyContinue |
        Where-Object Name -CMatch '^\d{21}-[a-f0-9]{32}\.json$' | Sort-Object Name -Descending | Select-Object -First 1
}

# A slow PC can need far longer than a few seconds before the worker claims its receipt.
function Test-BarqWinGetRunStarting([DateTime]$WrittenUtc) {
    ([DateTime]::UtcNow - $WrittenUtc).TotalSeconds -lt 120
}

function Test-BarqWinGetRunActive($Run) {
    if ($Run.status -cne 'Running' -or $Run.workerStarted -isnot [long]) { return $false }
    $id = 0
    if (![int]::TryParse([string]$Run.workerId,[ref]$id) -or $id -lt 1) { return $false }
    try {
        $process = [Diagnostics.Process]::GetProcessById($id)
        try { return !$process.HasExited -and $process.StartTime.ToUniversalTime().Ticks -eq $Run.workerStarted }
        finally { $process.Dispose() }
    } catch { return $false }
}

function Get-BarqWinGetRetryRows($Run) {
    if ($Run.action -ne 'Check') {
        $Run.rows | Where-Object outcome -CIn 'Pending','Working','Unknown','Failed','Cancelled'
    }
}

Export-ModuleMember -Function Save-BarqWinGetRun,New-BarqWinGetRun,Read-BarqWinGetRun,Get-BarqLatestWinGetRun,Test-BarqWinGetRunActive,Test-BarqWinGetRunStarting,Get-BarqWinGetRetryRows

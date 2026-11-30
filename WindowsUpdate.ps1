#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')

$restartStatus = 'Unavailable'
$restartRequired = $null
try {
    $systemInfo = New-Object -ComObject Microsoft.Update.SystemInfo
    $restartRequired = [bool]$systemInfo.RebootRequired
    $restartStatus = 'Observed'
} catch { $restartStatus = Get-BarqFailureStatus $_ }

$historyStatus = 'Unavailable'
$history = @()
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $count = [Math]::Min(8, $searcher.GetTotalHistoryCount())
    if ($count -gt 0) {
        $events = $searcher.QueryHistory(0,$count)
        $history = @(for ($index = 0; $index -lt $events.Count; $index++) {
            $entry = $events.Item($index)
            [pscustomobject]@{
                title=[string]$entry.Title
                dateUtc=[datetime]::SpecifyKind([datetime]$entry.Date,[DateTimeKind]::Utc)
                operation=[int]$entry.Operation
                result=[int]$entry.ResultCode
            }
        })
    }
    $historyStatus = 'Observed'
} catch { $historyStatus = Get-BarqFailureStatus $_ }

[pscustomobject]@{
    restartStatus=$restartStatus; restartRequired=$restartRequired
    historyStatus=$historyStatus; history=$history
}

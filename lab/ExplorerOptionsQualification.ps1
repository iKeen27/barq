#requires -Version 5.1
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')
function Get-BarqExplorerOptionsQualification {
    $null = Get-BarqStartupAppGuest -HyperVGuest
    $os = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if (@(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) {
        throw 'File Explorer qualification requires an offline Hyper-V guest.'
    }
    if ($os.EditionID -ceq 'Professional' -and [int]$os.CurrentBuild -eq 26300) {
        return 'Extensions','HiddenItems','TaskbarAlignment','TaskView'
    }
    if ($os.EditionID -cin 'Core','Professional' -and [int]$os.CurrentBuild -in 26100,26200) {
        return 'Extensions'
    }
    throw 'The Windows edition or build is outside the File Explorer lab scope.'
}

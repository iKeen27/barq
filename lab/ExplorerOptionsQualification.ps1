#requires -Version 5.1
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')
function Assert-BarqExplorerOptionsQualification {
    $null = Get-BarqStartupAppGuest -HyperVGuest
    $os = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($os.EditionID -cne 'Professional' -or $os.CurrentBuild -ne '26300' -or
        @(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) {
        throw 'File Explorer Apply requires the offline Windows 11 Pro build 26300 qualification guest.'
    }
}

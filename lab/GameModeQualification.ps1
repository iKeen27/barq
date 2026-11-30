#requires -Version 5.1
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')

function Assert-BarqGameModeQualification {
    $null = Get-BarqStartupAppGuest -HyperVGuest
    $version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($version.EditionID -cne 'Professional' -or $version.CurrentBuild -ne '26300' -or
        @(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) {
        throw 'Game Mode Apply requires the offline Windows 11 Pro build 26300 qualification guest.'
    }
}

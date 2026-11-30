#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)]$Report)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')
try {
    $guest = Get-BarqStartupAppGuest -HyperVGuest
    $version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($version.EditionID -cne 'Professional' -or $version.CurrentBuild -ne '26300' -or
        @(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) { return }
} catch { return }

$expected = Join-Path $guest.root 'App\Everything.exe'
$locations = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
    "HKU\$($guest.sid)\Software\Microsoft\Windows\CurrentVersion\Run"
$matches = @($Report.sections.Logon.entries | Where-Object {
    $_.source -ceq 'Logon' -and $_.name -ceq 'Everything' -and $_.executable -ieq $expected -and
        $_.location -in $locations -and $_.protection -cne 'Protected'
})
if ($matches.Count -ne 1) { return }
$status = & (Join-Path $PSScriptRoot 'EverythingStartupControl.ps1') -Action Inspect -HyperVGuest
if ($status.status -ceq 'EligibleForLab') { return $matches[0] }

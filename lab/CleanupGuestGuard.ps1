#requires -Version 5.1
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')

function Get-BarqCleanupGuestRoot {
    $null = Get-BarqStartupAppGuest -HyperVGuest
    $version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($version.EditionID -cne 'Professional' -or $version.CurrentBuild -ne '26300' -or
        @(Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up').Count) {
        throw 'Cleanup lab requires an offline Hyper-V guest running Windows 11 Pro build 26300.'
    }
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\CleanupUiLab'
}

function Get-BarqCleanupFixtureNames { 'remove.tmp','keep.tmp','locked.tmp','replaced.tmp' }

function Get-BarqCleanupFixtureRoot([string]$TempRoot,[string]$CaseId) {
    if ($CaseId -cnotmatch '^[a-f0-9]{32}$') { throw 'Invalid cleanup case.' }
    Join-Path $TempRoot "BarqCleanupLab-$CaseId"
}

function Assert-BarqCleanupLabDirectory([string]$Path) {
    for ($current = $Path; $current; $current = [IO.Path]::GetDirectoryName($current)) {
        try { $attributes = [IO.File]::GetAttributes($current) }
        catch [IO.FileNotFoundException] { continue }
        catch [IO.DirectoryNotFoundException] { continue }
        if (($attributes -band [IO.FileAttributes]::ReparsePoint) -or
            !($attributes -band [IO.FileAttributes]::Directory)) {
            throw 'Cleanup lab requires ordinary directories.'
        }
    }
}

#requires -Version 5.1

function Get-BarqStartupAppGuest([switch]$HyperVGuest) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $leaf = ($identity.Name -split '\\')[-1]
        $sid = $identity.User.Value
    } finally { $identity.Dispose() }
    $root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\StartupAppLab'
    if (!$HyperVGuest) {
        if ($leaf -cne 'WDAGUtilityAccount' -or ![Environment]::Is64BitProcess) {
            throw 'This action is restricted to the x64 Windows Sandbox test account.'
        }
        return [pscustomobject]@{sid=$sid; root=$root; results='C:\BarqStartupAppResults'}
    }
    $machine = Get-CimInstance Win32_ComputerSystem
    $version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if (![Environment]::Is64BitProcess -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or
        $machine.Manufacturer -ne 'Microsoft Corporation' -or $machine.Model -ne 'Virtual Machine' -or
        [int]$version.CurrentBuild -lt 22000 -or $version.EditionID -notin 'Core','Professional') {
        throw 'Qualification mode requires a disposable Hyper-V guest running Windows 11 Home or Pro x64.'
    }
    [pscustomobject]@{sid=$sid; root=$root; results=(Join-Path $root 'Results')}
}

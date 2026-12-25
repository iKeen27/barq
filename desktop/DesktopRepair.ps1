#requires -Version 5.1
# The parts of Fix a problem and Windows features that need no administrator permission.
param([Parameter(Mandatory)][ValidateSet('Features','Installer','SaveNetwork')][string]$Action)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
switch ($Action) {
    'Features' {
        $states = @{}
        foreach ($row in Get-CimInstance Win32_OptionalFeature -Property Name,InstallState) { $states[$row.Name] = [int]$row.InstallState }
        $restart = Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        ConvertTo-Json @{states=$states;restart=$restart;build=[Environment]::OSVersion.Version.Build} -Compress
    }
    'Installer' {
        # Microsoft's documented way to bring back WinGet for the signed-in account.
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe
        ConvertTo-Json @{status='Registered'} -Compress
    }
    'SaveNetwork' {
        Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
        $folder = Join-Path (Get-BarqDataRoot) 'Network'
        $null = [IO.Directory]::CreateDirectory($folder)
        $file = Join-Path $folder ([DateTime]::Now.ToString('yyyyMMdd-HHmmss') + '.txt')
        $text = @(& (Join-Path $env:SystemRoot 'System32\ipconfig.exe') /all) + @(& (Join-Path $env:SystemRoot 'System32\netsh.exe') interface ipv4 dump)
        [IO.File]::WriteAllLines($file,[string[]]$text)
        ConvertTo-Json @{status='Saved'} -Compress
    }
}

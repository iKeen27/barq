#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','ReadPreference','Apply','Restore')][string]$Action='Inspect',
    [string]$ExpectedPath,
    [ValidatePattern('^(Absent|[0-9A-F]{64})$')][string]$ExpectedToken
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$module = Join-Path $PSScriptRoot 'lib\Barq.GpuPreference.psm1'
Import-Module $module
$hive = [Microsoft.Win32.Registry]::CurrentUser
$keyPath = 'Software\Microsoft\DirectX\UserGpuPreferences'
$recovery = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\FortniteGraphicsRecovery'
$hasRecovery = [IO.File]::Exists((Join-Path $recovery 'Original.bin'))
if ($Action -eq 'Restore') {
    if ($PSCmdlet.ShouldProcess('Saved Fortnite graphics preference for this account','Restore')) {
        return [pscustomobject]@{status=(Invoke-BarqGpuPreference -Action Restore -Hive $hive -KeyPath $keyPath -RecoveryRoot $recovery)}
    }
    return
}
$binary = 'FortniteClient-Win64-Shipping.exe'
$installTargets = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$candidates = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($game in @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($binary)) -ErrorAction SilentlyContinue)) {
    try {
        $path = $game.Path
        if ($path -and $path -match '^\w:\\' -and [IO.Path]::GetFileName($path) -ieq $binary -and
            [IO.File]::Exists($path)) { $null = $candidates.Add([IO.Path]::GetFullPath($path)) }
    } catch { continue }
}
$manifests = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Epic\EpicGamesLauncher\Data\Manifests'
foreach ($file in @(Get-ChildItem -LiteralPath $manifests -File -Filter '*.item' -ErrorAction SilentlyContinue)) {
    if ($file.Length -gt 1MB) { continue }
    try {
        $manifest = [IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json
        $appName = $manifest.PSObject.Properties['AppName']
        $location = $manifest.PSObject.Properties['InstallLocation']
        if (!$appName -or $appName.Value -cne 'Fortnite' -or !$location -or $location.Value -isnot [string] -or
            $location.Value -notmatch '^\w:\\') { continue }
        $path = [IO.Path]::GetFullPath((Join-Path $location.Value "FortniteGame\Binaries\Win64\$binary"))
        if ([IO.File]::Exists($path)) {
            $null = $candidates.Add($path)
            $null = $installTargets.Add($path)
        }
    } catch { continue }
}

# The current Epic launcher keeps no manifests in the shared folder. Windows still lists the game as installed.
if (!$installTargets.Count) {
    foreach ($entry in @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue)) {
        $name = $entry.PSObject.Properties['DisplayName']
        $location = $entry.PSObject.Properties['InstallLocation']
        if (!$name -or $name.Value -cne 'Fortnite' -or !$location -or $location.Value -notmatch '^\w:\\') { continue }
        try { $path = [IO.Path]::GetFullPath((Join-Path $location.Value "FortniteGame\Binaries\Win64\$binary")) } catch { continue }
        if ([IO.File]::Exists($path)) { $null = $candidates.Add($path); $null = $installTargets.Add($path) }
    }
}

$status = 'NotFound'
$path = $null
$stateToken = $null
if ($candidates.Count -gt 1) { $status = 'Ambiguous' }
if ($candidates.Count -eq 1) {
    $path = $candidates | Select-Object -First 1
    try {
        $stored = Read-BarqGpuPreference $hive $keyPath $path
        $status = $stored.preference
        $stateToken = $stored.token
    } catch [UnauthorizedAccessException] { $status = 'Unknown'; $stateToken = $null }
    catch [Security.SecurityException] { $status = 'Unknown'; $stateToken = $null }
}

if ($Action -eq 'ReadPreference') { return $status }

$adapters = @()
$adapterStatus = 'Unavailable'
try {
    $displayDevices = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object {
        $_.Status -eq 'OK' -and $_.PNPDeviceID -like 'PCI\VEN_*' -and $_.Name
    } | Sort-Object PNPDeviceID -Unique)
    $adapters = @($displayDevices | ForEach-Object { $_.Name })
    if ($adapters.Count) { $adapterStatus = 'Observed' }
} catch {}
$windowsBuild = 0
try { $windowsBuild = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild) } catch {}
$canApply = $windowsBuild -ge 22000 -and $adapters.Count -ge 2 -and $path -and $installTargets.Contains($path) -and
    $status -in 'WindowsDefault','PowerSaving' -and !$hasRecovery
if ($Action -eq 'Apply') {
    if (!$ExpectedPath -or !$ExpectedToken) { throw 'Preview the Fortnite graphics preference first.' }
    if (!$canApply -or $path -ine $ExpectedPath -or $stateToken -cne $ExpectedToken) {
        return [pscustomobject]@{status='GraphicsChanged'}
    }
    if ($PSCmdlet.ShouldProcess($path,'Set High performance graphics preference')) {
        $invoke = @{Action='Apply'; Hive=$hive; KeyPath=$keyPath; RecoveryRoot=$recovery; Target=$path;
            Expected=$ExpectedToken; RecoveryFiles=@($PSCommandPath,$module)}
        return [pscustomobject]@{status=(Invoke-BarqGpuPreference @invoke)}
    }
    return
}
[pscustomobject]@{preference=$status; executable=$path; adapterStatus=$adapterStatus; adapters=$adapters; stateToken=$stateToken;
    canApply=[bool]$canApply; hasRecovery=$hasRecovery}

#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','Apply','Restore')][string]$Action='Inspect',
    [ValidateSet('Light','Dark','WindowsDark','AppsDark')][string]$Mode,
    [ValidatePattern('^(?:0|1|Default)/(?:0|1|Default)$')][string]$Expected
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$path = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$names = 'SystemUsesLightTheme','AppsUseLightTheme'
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\WindowsColorsRecovery'
$backup = Join-Path $root 'Original.bin'
$guard = Join-Path $PSScriptRoot 'lab\WindowsColorsQualification.ps1'
$pattern = '^(?:0|1|Default)/(?:0|1|Default)$'
$targets = @{Light='1/1'; Dark='0/0'; WindowsDark='0/1'; AppsDark='1/0'}

function Read-ColorState {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path,$false)
    try {
        $values = @(foreach ($name in $names) {
            if (!$key -or $name -notin $key.GetValueNames()) { 'Default'; continue }
            $value = $key.GetValue($name)
            if ($key.GetValueKind($name) -eq [Microsoft.Win32.RegistryValueKind]::DWord -and $value -in 0,1) { [string]$value }
            else { 'Unknown' }
        })
        [pscustomobject]@{values=$values; token=($values -join '/'); keyExists=($null -ne $key)}
    } finally { if ($key) { $key.Dispose() } }
}

$approved = $false
if ([IO.File]::Exists($guard)) {
    try { . $guard; Assert-BarqWindowsColorsQualification; $approved = $true } catch { if ($Action -ne 'Inspect') { throw } }
}
if ($Action -eq 'Inspect') {
    $state = try { Read-ColorState } catch [UnauthorizedAccessException] { $null } catch [Security.SecurityException] { $null }
    $windows = 'Unknown'
    $apps = 'Unknown'
    $kind = 'Unknown'
    if ($state) {
        $labels = @{'0'='Dark'; '1'='Light'; Default='Default'; Unknown='Unknown'}
        $windows = $labels[$state.values[0]]
        $apps = $labels[$state.values[1]]
        $kind = if ('Unknown' -in $windows,$apps) {'Unknown'} elseif ('Default' -in $windows,$apps) {'Default'}
            elseif ($windows -eq $apps) {$windows} else {'Custom'}
    }
    return [pscustomobject]@{windows=$windows; apps=$apps; mode=$kind; expected=$(if ($state) {$state.token});
        canApply=($approved -and $state -and $state.keyExists -and $state.token -match $pattern); hasRecovery=[IO.File]::Exists($backup)}
}
if (!$approved) { throw 'Color mode Apply is unavailable on this device.' }
if ($Action -eq 'Apply' -and (!$Mode -or !$Expected)) { throw 'Preview the current color modes and select a target.' }
if (!$PSCmdlet.ShouldProcess('Windows and app color modes for the current account',$Action)) { return }

Add-Type -AssemblyName System.Security
$null = [IO.Directory]::CreateDirectory($root)
$lock = [IO.File]::Open((Join-Path $root 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $current = Read-ColorState
    if (!$current.keyExists -or $current.token -notmatch $pattern) { return [pscustomobject]@{status='ColorsChanged'} }
    $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
    if ($Action -eq 'Apply') {
        if ($current.token -cne $Expected) { return [pscustomobject]@{status='ColorsChanged'} }
        if ([IO.File]::Exists($backup)) { return [pscustomobject]@{status='ColorsRestoreFirst'} }
        $target = $targets[$Mode]
        if ($current.token -ceq $target) { return [pscustomobject]@{status='ColorsAlreadySet'} }
        $null = [IO.Directory]::CreateDirectory((Join-Path $root 'lab'))
        foreach ($file in 'WindowsColors.ps1','lab\WindowsColorsQualification.ps1','lab\StartupAppGuestGuard.ps1') {
            $source = Join-Path $PSScriptRoot $file
            $destination = Join-Path $root $file
            if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
            if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) { throw 'Independent recovery copy could not be verified.' }
        }
        $record = @{schema=1; original=$current.token; applied=$target; machine=$machine}
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
        $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
        $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        [IO.File]::Move($temporary,$backup)
    } else {
        if (![IO.File]::Exists($backup)) { return [pscustomobject]@{status='ColorsNoRecovery'} }
        if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid color recovery record.' }
        $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
        $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.original -notmatch $pattern -or $record.applied -cnotin $targets.Values -or
            $record.original -ceq $record.applied) { throw 'Invalid color recovery record.' }
        $target = $record.original
        $applied = $record.applied -split '/'
        $original = $target -split '/'
        for ($i = 0; $i -lt $names.Count; $i++) {
            if ($current.values[$i] -cnotin $applied[$i],$original[$i]) { return [pscustomobject]@{status='ColorsChanged'} }
        }
    }
    if ((Read-ColorState).token -cne $current.token) { return [pscustomobject]@{status='ColorsChanged'} }
    $values = $target -split '/'
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path,$true)
    if (!$key) { throw 'Windows color settings are unavailable.' }
    try {
        for ($i = 0; $i -lt $names.Count; $i++) {
            if ($current.values[$i] -ceq $values[$i]) { continue }
            if ($values[$i] -ceq 'Default') { $key.DeleteValue($names[$i],$false) }
            else { $key.SetValue($names[$i],[int]$values[$i],[Microsoft.Win32.RegistryValueKind]::DWord) }
        }
        $key.Flush()
    } finally { $key.Dispose() }
    if ((Read-ColorState).token -cne $target) { throw 'Color mode verification failed.' }
    try {
        if (!('Barq.ColorNotification' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Barq {
    public static class ColorNotification {
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr SendMessageTimeout(IntPtr window, uint message, UIntPtr wParam,
            string section, uint flags, uint timeout, out UIntPtr result);
        public static void Refresh() {
            UIntPtr result;
            SendMessageTimeout(new IntPtr(0xFFFF), 0x001A, UIntPtr.Zero, "ImmersiveColorSet", 2, 20, out result);
        }
    }
}
'@
        }
        [Barq.ColorNotification]::Refresh()
    } catch { Write-Verbose 'The desktop color refresh notification was unavailable.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status='ColorsRestored'}
    }
    return [pscustomobject]@{status='ColorsApplied'}
} finally { $lock.Dispose() }

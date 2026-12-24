#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','Apply','Restore')][string]$Action='Inspect',
    [ValidateSet('Explorer','Taskbar')][string]$Area='Explorer',
    [ValidateSet('Extensions','HiddenItems','TaskbarAlignment','TaskView')][string]$Setting,
    [ValidateSet('Show','Hide','Left','Center')][string]$Value,
    [ValidateSet('Show','Hide','Left','Center','Default')][string]$Expected
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$path = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$options = [ordered]@{
    Extensions = @{name='HideFileExt'; area='Explorer'; values=@{Show=0; Hide=1}}
    HiddenItems = @{name='Hidden'; area='Explorer'; values=@{Show=1; Hide=2}}
    TaskbarAlignment = @{name='TaskbarAl'; area='Taskbar'; values=@{Left=0; Center=1}}
    TaskView = @{name='ShowTaskViewButton'; area='Taskbar'; values=@{Show=1; Hide=0}}
}
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\ExplorerOptionsRecovery'
$guard = Join-Path $PSScriptRoot 'lab\ExplorerOptionsQualification.ps1'

function Read-ExplorerOption($Option) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path,$false)
    try {
        if (!$key) { return 'Unavailable' }
        if ($Option.name -notin $key.GetValueNames()) { return 'Default' }
        if ($key.GetValueKind($Option.name) -ne [Microsoft.Win32.RegistryValueKind]::DWord) { return 'Unknown' }
        $stored = $key.GetValue($Option.name)
        foreach ($entry in $Option.values.GetEnumerator()) {
            if ($stored -eq $entry.Value) { return $entry.Key }
        }
        return 'Unknown'
    } finally { if ($key) { $key.Dispose() } }
}

$approved = @()
if ([IO.File]::Exists($guard)) {
    try { . $guard; $approved = @(Get-BarqExplorerOptionsQualification) } catch { if ($Action -ne 'Inspect') { throw } }
}
if ($Action -eq 'Inspect') {
    foreach ($name in $options.Keys) {
        $option = $options[$name]
        if ($option.area -ne $Area) { continue }
        $state = try { Read-ExplorerOption $option } catch [UnauthorizedAccessException] { 'Unavailable' } catch [Security.SecurityException] { 'Unavailable' }
        [pscustomobject]@{setting=$name; state=$state; canApply=($name -cin $approved -and ($state -ceq 'Default' -or $state -in $option.values.Keys));
            hasRecovery=[IO.File]::Exists((Join-Path $root "$name.bin"))}
    }
    return
}
if (!$Setting) { throw 'Select a Windows shell preference.' }

$Setting = $options.Keys | Where-Object { $_ -ieq $Setting } | Select-Object -First 1
if ($Setting -cnotin $approved) { throw 'This File Explorer change is unavailable on this device.' }
$option = $options[$Setting]
if ($Action -eq 'Apply' -and (!$Expected -or $Value -notin $option.values.Keys -or
    ($Expected -ine 'Default' -and $Expected -notin $option.values.Keys))) { throw 'Preview the selected preference and choose a valid value.' }
if ($Action -eq 'Apply') {
    $Value = $option.values.Keys | Where-Object { $_ -ieq $Value } | Select-Object -First 1
    $Expected = @($option.values.Keys) + 'Default' | Where-Object { $_ -ieq $Expected } | Select-Object -First 1
}
if (!$PSCmdlet.ShouldProcess("$Setting for the current Windows account",$Action)) { return }
$backup = Join-Path $root "$Setting.bin"
Add-Type -AssemblyName System.Security
$null = [IO.Directory]::CreateDirectory($root)
$lock = [IO.File]::Open((Join-Path $root 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $current = Read-ExplorerOption $option
    $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
    if ($Action -eq 'Apply') {
        if ($current -cne $Expected) { return [pscustomobject]@{status='ExplorerChanged'} }
        if ([IO.File]::Exists($backup)) { return [pscustomobject]@{status='ExplorerRestoreFirst'} }
        if ($current -ceq $Value) { return [pscustomobject]@{status='ExplorerAlreadySet'} }
        $target = $Value
        $null = [IO.Directory]::CreateDirectory((Join-Path $root 'lab'))
        foreach ($file in 'ExplorerOptions.ps1','lab\ExplorerOptionsQualification.ps1','lab\StartupAppGuestGuard.ps1') {
            $source = Join-Path $PSScriptRoot $file
            $destination = Join-Path $root $file
            if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
            if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) { throw 'Independent recovery copy could not be verified.' }
        }
        $record = @{schema=1; setting=$Setting; original=$current; applied=$target; machine=$machine}
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
        $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
        $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        [IO.File]::Move($temporary,$backup)
    } else {
        if (![IO.File]::Exists($backup)) { return [pscustomobject]@{status='ExplorerNoRecovery'} }
        if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid File Explorer recovery record.' }
        $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
        $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.setting -cne $Setting -or
            ($record.original -cne 'Default' -and $record.original -cnotin $option.values.Keys) -or
            $record.applied -cnotin $option.values.Keys -or
            $record.original -ceq $record.applied) { throw 'Invalid File Explorer recovery record.' }
        if ($current -cnotin $record.original,$record.applied) { return [pscustomobject]@{status='ExplorerChanged'} }
        $target = $record.original
    }
    if ((Read-ExplorerOption $option) -cne $current) { return [pscustomobject]@{status='ExplorerChanged'} }
    if ($current -cne $target) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path,$true)
        if (!$key) { throw 'File Explorer settings are unavailable.' }
        try {
            if ($target -ceq 'Default') { $key.DeleteValue($option.name,$false) }
            else { $key.SetValue($option.name,[int]$option.values[$target],[Microsoft.Win32.RegistryValueKind]::DWord) }
            $key.Flush()
        } finally { $key.Dispose() }
    }
    if ((Read-ExplorerOption $option) -cne $target) { throw 'File Explorer setting verification failed.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root "$Setting-Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status='ExplorerRestored'}
    }
    return [pscustomobject]@{status='ExplorerApplied'}
} finally { $lock.Dispose() }

#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','ReadPreference','Apply','Restore')][string]$Action='Inspect',
    [ValidateSet('On','Off','Default')][string]$Expected,
    [ValidateSet('On','Off')][string]$Desired='On'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$setting = 'AutoGameModeEnabled'
$registryPath = 'Software\Microsoft\GameBar'
$stateRoot = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\GameModeRecovery'
$backup = Join-Path $stateRoot 'Original.bin'
$absentBackup = Join-Path $stateRoot 'AbsentOriginal.bin'
$guard = Join-Path $PSScriptRoot 'lab\GameModeQualification.ps1'

function Read-GameMode {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($registryPath,$false)
    try {
        if (!$key -or $setting -notin $key.GetValueNames()) { return 'Default' }
        if ($key.GetValueKind($setting) -ne [Microsoft.Win32.RegistryValueKind]::DWord) { return 'Unknown' }
        switch ($key.GetValue($setting)) {
            0 { return 'Off' }
            1 { return 'On' }
            default { return 'Unknown' }
        }
    } finally { if ($key) { $key.Dispose() } }
}

if ($Action -eq 'ReadPreference') {
    try { return (Read-GameMode) } catch [UnauthorizedAccessException] { return 'Unknown' } catch [Security.SecurityException] { return 'Unknown' }
}

$approved = $false
$lab = [IO.File]::Exists($guard) -and !($PSScriptRoot -ieq $stateRoot -and $Action -eq 'Restore')
try {
    if ($lab) {
        . $guard
        Assert-BarqGameModeQualification
        $approved = $true
    } else {
        $build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild)
        $product = Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions' -Name ProductType
        $approved = $build -ge 22000 -and $product -ceq 'WinNT'
    }
} catch { if ($Action -ne 'Inspect') { throw } }
if ($Action -eq 'Inspect') {
    $state = try { Read-GameMode } catch [UnauthorizedAccessException] { 'Unknown' } catch [Security.SecurityException] { 'Unknown' }
    $saved = [IO.File]::Exists($backup) -or [IO.File]::Exists($absentBackup)
    $usable = $approved -and $state -cin 'On','Off','Default'
    return [pscustomobject]@{state=$state; canApply=($usable -and !$saved -and $state -cne 'On'); canRestore=($usable -and $saved); hasRecovery=$saved}
}
if (!$approved) { throw 'Game Mode changes require Windows 11 or the qualified lab.' }
if ($Action -eq 'Apply' -and !$Expected) { throw 'Preview the current Game Mode value first.' }
if (!$PSCmdlet.ShouldProcess('Game Mode for the current Windows account',$Action)) { return }

Add-Type -AssemblyName System.Security
$null = [IO.Directory]::CreateDirectory($stateRoot)
$lock = [IO.File]::Open((Join-Path $stateRoot 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $current = Read-GameMode
    $explicitSaved = [IO.File]::Exists($backup)
    $absentSaved = [IO.File]::Exists($absentBackup)
    if ($explicitSaved -and $absentSaved) { throw 'Conflicting Game Mode recovery records.' }
    if ($Action -eq 'Apply') {
        if ($current -cne $Expected) { return [pscustomobject]@{status='GameModeChanged'} }
        if ($current -ceq $Desired) { return [pscustomobject]@{status='GameModeApplied'} }
        if ($explicitSaved -or $absentSaved) { return [pscustomobject]@{status='GameModeRestoreFirst'} }
        if ($current -ceq 'Default') { $backup = $absentBackup }
        $target = $Desired
        $recoveryFiles = @('GameMode.ps1')
        if ($lab) {
            $null = [IO.Directory]::CreateDirectory((Join-Path $stateRoot 'lab'))
            $recoveryFiles += 'lab\GameModeQualification.ps1','lab\StartupAppGuestGuard.ps1'
        }
        foreach ($file in $recoveryFiles) {
            $source = Join-Path $PSScriptRoot $file
            $destination = Join-Path $stateRoot $file
            if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
            if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) {
                throw 'Could not verify the independent recovery script.'
            }
        }
        $record = @{schema=1; original=$current; applied=$target; machine=(Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid)}
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
        $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
        $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            [IO.File]::Move($temporary,$backup)
        } finally { [IO.File]::Delete($temporary) }
    } else {
        if ($absentSaved) { $backup = $absentBackup }
        if (![IO.File]::Exists($backup)) { return [pscustomobject]@{status='GameModeNoRecovery'} }
        if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid Game Mode recovery record.' }
        $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
        $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        $allowedOriginal = if ($absentSaved) { @('Default') } else { @('On','Off') }
        if ($record.schema -ne 1 -or $record.original -cnotin $allowedOriginal -or $record.applied -cnotin 'On','Off' -or
            $record.original -ceq $record.applied -or
            $record.machine -cne (Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid)) {
            throw 'Invalid Game Mode recovery record.'
        }
        $target = $record.original
        if ($current -cnotin $record.original,$record.applied) { return [pscustomobject]@{status='GameModeChanged'} }
    }
    if ((Read-GameMode) -cne $current) { return [pscustomobject]@{status='GameModeChanged'} }
    if ($current -cne $target) {
        $key = if ($target -ceq 'Default') {
            [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($registryPath,$true)
        } else {
            [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($registryPath)
        }
        if (!$key) { throw 'Game Mode settings are unavailable.' }
        try {
            if ($target -ceq 'Default') { $key.DeleteValue($setting,$false) }
            else { $key.SetValue($setting,[int]($target -ceq 'On'),[Microsoft.Win32.RegistryValueKind]::DWord) }
            $key.Flush()
        } finally { $key.Dispose() }
    }
    if ((Read-GameMode) -cne $target) { throw 'Game Mode verification failed.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $stateRoot "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status='GameModeRestored'}
    }
    return [pscustomobject]@{status='GameModeApplied'}
} finally { $lock.Dispose() }

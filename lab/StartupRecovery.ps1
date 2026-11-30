#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Seed','Preview','Apply','Restore','Status')][string]$Action,
    [string]$FixtureRoot,
    [ValidateSet('None','AfterBackup','AfterChange')][string]$InterruptAt = 'None'
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
$name = 'BarqPhase02LabMarker'
$runKey = 'Software\Microsoft\Windows\CurrentVersion\Run'
$command = '"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%LOCALAPPDATA%\Barq\Phase02Lab\Recovery\Write-StartupMarker.ps1"'
$kind = 'ExpandString'
$fixture = [bool]$FixtureRoot
if (!$fixture) {
    # This entry point is only for the isolated Windows Sandbox test account.
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        if (($identity.Name -split '\\')[-1] -cne 'WDAGUtilityAccount') {
            throw 'Registry mode requires the Windows Sandbox test account.'
        }
    } finally { $identity.Dispose() }
    $root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\Phase02Lab'
} else {
    $root = [IO.Path]::GetFullPath($FixtureRoot)
}

$state = Join-Path $root 'Recovery'
$entryFile = Join-Path $root 'Fixture-Run-Entry.json'
$preview = Join-Path $state 'Preview.json'
$backup = Join-Path $state 'Original.json'

function Write-Record($Record, [string]$Path) {
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $stream = [IO.FileStream]::new($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Compress))
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        [IO.File]::Move($temp,$Path)
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Read-Record([string]$Path) {
    if (![IO.File]::Exists($Path)) { return $null }
    if ([IO.FileInfo]::new($Path).Length -gt 4096) { throw 'Invalid lab record size.' }
    [IO.File]::ReadAllText($Path) | ConvertFrom-Json
}

function Read-Entry {
    if ($fixture) { return Read-Record $entryFile }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$false)
    if (!$key) { return $null }
    try {
        if ($name -notin $key.GetValueNames()) { return $null }
        [pscustomobject]@{
            Value=$key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            Kind=$key.GetValueKind($name).ToString()
        }
    } finally { $key.Dispose() }
}

function Test-LabEntry($Entry) {
    $null -ne $Entry -and $Entry.Value -is [string] -and $Entry.Value -ceq $command -and $Entry.Kind -ceq $kind
}

function New-Entry($Record) {
    if (Read-Entry) { throw 'A lab entry already exists.' }
    if ($fixture) { Write-Record $Record $entryFile; return }
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($runKey)
    try {
        if ($name -in $key.GetValueNames()) { throw 'A lab entry appeared before the write.' }
        $key.SetValue($name,$Record.Value,[Microsoft.Win32.RegistryValueKind]::ExpandString)
        $key.Flush()
    } finally { $key.Dispose() }
}

function Remove-Entry {
    if (!(Test-LabEntry (Read-Entry))) { throw 'Lab entry changed after preview.' }
    if ($fixture) { [IO.File]::Delete($entryFile); return }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$true)
    if (!$key) { throw 'Startup key disappeared before the write.' }
    try {
        $current = $key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($current -cne $command -or $key.GetValueKind($name).ToString() -cne $kind) {
            throw 'Lab entry changed immediately before the write.'
        }
        $key.DeleteValue($name,$true)
        $key.Flush()
    } finally { $key.Dispose() }
}

if ($Action -eq 'Status') {
    $entry = Read-Entry
    return [pscustomobject]@{
        Entry=$(if (!$entry) {'Absent'} elseif (Test-LabEntry $entry) {'Expected'} else {'Changed'})
        BackupAvailable=(Test-LabEntry (Read-Record $backup))
        MarkerPresent=[IO.File]::Exists((Join-Path $root 'marker.txt'))
    }
}

$null = [IO.Directory]::CreateDirectory($state)
$lockPath = Join-Path $state 'Lab.lock'
$lock = [IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    switch ($Action) {
        'Seed' {
            if ([IO.File]::Exists($backup) -or [IO.File]::Exists($preview)) {
                throw 'Use a fresh lab state for Seed.'
            }
            New-Entry ([pscustomobject]@{Value=$command; Kind=$kind})
            if (!(Test-LabEntry (Read-Entry))) { throw 'Seed could not be verified.' }
            'SeedVerified'
        }
        'Preview' {
            $entry = Read-Entry
            if (!(Test-LabEntry $entry)) { throw 'The expected lab entry is unavailable.' }
            Write-Record $entry $preview
            'PreviewSaved'
        }
        'Apply' {
            if (!(Test-LabEntry (Read-Record $preview)) -or !(Test-LabEntry (Read-Entry))) {
                throw 'The preview and current entry must match the lab entry.'
            }
            $existing = Read-Record $backup
            if ($existing) {
                if (!(Test-LabEntry $existing)) { throw 'The existing recovery record is invalid.' }
            } else {
                Write-Record (Read-Entry) $backup
            }
            if (!(Test-LabEntry (Read-Record $backup))) { throw 'Recovery record could not be verified.' }
            $recoveryScript = Join-Path $state 'StartupRecovery.ps1'
            if (![IO.File]::Exists($recoveryScript)) {
                [IO.File]::Copy($PSCommandPath,$recoveryScript,$false)
            }
            if ((Get-FileHash -LiteralPath $recoveryScript).Hash -ne (Get-FileHash -LiteralPath $PSCommandPath).Hash) {
                throw 'The independent recovery script does not match the lab script.'
            }
            if ($InterruptAt -eq 'AfterBackup') { throw 'Simulated interruption after durable backup.' }
            Remove-Entry
            if ($InterruptAt -eq 'AfterChange') { throw 'Simulated interruption after target removal.' }
            if (Read-Entry) { throw 'Disable could not be verified.' }
            'DisableVerified'
        }
        'Restore' {
            $original = Read-Record $backup
            if (!(Test-LabEntry $original)) { throw 'A valid recovery record is required.' }
            $current = Read-Entry
            if ($current) {
                if (!(Test-LabEntry $current)) { throw 'Restore conflicts with a changed entry.' }
                return 'OriginalAlreadyPresent'
            }
            New-Entry $original
            if (!(Test-LabEntry (Read-Entry))) { throw 'Restored value or type does not match.' }
            'RestoreVerified'
        }
    }
} finally { $lock.Dispose() }

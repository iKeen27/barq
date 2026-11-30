#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('Inspect','Preview','Apply','Restore')][string]$Action,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$Id,
    [switch]$HyperVGuest
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')
$guest = Get-BarqStartupAppGuest -HyperVGuest:$HyperVGuest
$sid = $guest.sid
$root = $guest.root
$expectedExe = Join-Path $root 'App\Everything.exe'
$recovery = Join-Path $root 'Recovery'
$digest = '4C994DA9C376CE264FB4F0B8A46D76ABAD3CE160D0CB8AA85883867EBC725FD4'
$entryName = 'Everything'
$runKey = 'Software\Microsoft\Windows\CurrentVersion\Run'
$computer = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid).MachineGuid

function Read-Entry($Key) {
    if (!$Key -or $entryName -notin $Key.GetValueNames()) { return $null }
    [pscustomobject]@{
        value=$Key.GetValue($entryName,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        kind=$Key.GetValueKind($entryName).ToString()
    }
}

function Test-ExactEntry($Left,$Right) {
    $null -ne $Left -and $null -ne $Right -and $Left.value -is [string] -and
        $Left.kind -ceq $Right.kind -and $Left.value -ceq $Right.value
}

function Test-ApprovedApp($Entry) {
    if (!$Entry -or $Entry.kind -cnotin 'String','ExpandString' -or $Entry.value -isnot [string]) { return $false }
    $command = [regex]::Match($Entry.value,'^"(?<path>[a-zA-Z]:\\[^"]+\\Everything\.exe)" -startup$')
    if (!$command.Success -or $command.Groups['path'].Value -ine $expectedExe) { return $false }
    try {
        for ($part = $expectedExe; $part; $part = [IO.Path]::GetDirectoryName($part)) {
            if ([IO.File]::GetAttributes($part) -band [IO.FileAttributes]::ReparsePoint) { return $false }
        }
        return (Get-FileHash -LiteralPath $expectedExe -Algorithm SHA256).Hash -ceq $digest
    } catch { return $false }
}

function Write-ProtectedRecord([string]$Path,$Record) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Compress))
    $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        [IO.File]::Move($temp,$Path)
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

function Read-ProtectedRecord([string]$Path) {
    if (![IO.File]::Exists($Path) -or [IO.FileInfo]::new($Path).Length -gt 8192) { throw 'Recovery record unavailable.' }
    $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($Path),$null,'CurrentUser')
    $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    if ($record.schema -ne 1 -or $record.id -cne $Id -or $record.sid -cne $sid -or
        $record.computer -cne $computer -or !(Test-ApprovedApp $record.entry)) { throw 'Recovery identity mismatch.' }
    return $record
}

if ($Action -in 'Inspect','Preview') {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$false)
    try { $current = Read-Entry $key } finally { if ($key) { $key.Dispose() } }
    $status = if (!$current) {'Absent'} elseif (Test-ApprovedApp $current) {'EligibleForLab'} else {'ReportOnly'}
    if ($Action -eq 'Inspect' -or $status -ne 'EligibleForLab') { return [pscustomobject]@{status=$status} }
    Add-Type -AssemblyName System.Security
    $id = [guid]::NewGuid().ToString('N')
    $dir = Join-Path $recovery $id
    $record = [pscustomobject]@{schema=1; id=$id; sid=$sid; computer=$computer; utc=[datetime]::UtcNow.ToString('o'); entry=$current}
    $null = [IO.Directory]::CreateDirectory($dir)
    Write-ProtectedRecord (Join-Path $dir 'Preview.bin') $record
    return [pscustomobject]@{status='PreviewSaved'; id=$id}
}

if (!$Id) { throw 'A preview or recovery ID is required.' }
if (!$PSCmdlet.ShouldProcess('Everything current-user Run entry',$Action)) { return }
Add-Type -AssemblyName System.Security
$dir = Join-Path $recovery $Id
$backup = Join-Path $dir 'Original.bin'
$lock = [IO.File]::Open((Join-Path $dir 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$key = $null
try {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($runKey,$true)
    if (!$key) { throw 'The current-user Run key is unavailable.' }
    if ($Action -eq 'Apply') {
        $plan = Read-ProtectedRecord (Join-Path $dir 'Preview.bin')
        $created = [datetime]::Parse([string]$plan.utc).ToUniversalTime()
        $now = [datetime]::UtcNow
        if ($created -lt $now.AddHours(-1) -or $created -gt $now) { throw 'Preview expired.' }
        if (!(Test-ExactEntry (Read-Entry $key) $plan.entry)) { return [pscustomobject]@{status='ChangedSincePreview'; id=$Id} }
        $copy = Join-Path $dir 'EverythingStartupControl.ps1'
        if (![IO.File]::Exists($copy)) { [IO.File]::Copy($PSCommandPath,$copy,$false) }
        if ((Get-FileHash -LiteralPath $copy).Hash -cne (Get-FileHash -LiteralPath $PSCommandPath).Hash) {
            throw 'Independent recovery script failed verification.'
        }
        $guard = Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1'
        $durableGuard = Join-Path $dir 'StartupAppGuestGuard.ps1'
        if (![IO.File]::Exists($durableGuard)) { [IO.File]::Copy($guard,$durableGuard,$false) }
        if ((Get-FileHash -LiteralPath $guard).Hash -cne (Get-FileHash -LiteralPath $durableGuard).Hash) {
            throw 'Independent recovery guard failed verification.'
        }
        if (![IO.File]::Exists($backup)) { Write-ProtectedRecord $backup $plan }
        $original = Read-ProtectedRecord $backup
        if (!(Test-ExactEntry $original.entry $plan.entry)) { throw 'Existing backup conflicts with preview.' }
        if (!(Test-ExactEntry (Read-Entry $key) $original.entry)) { return [pscustomobject]@{status='ChangedSincePreview'; id=$Id} }
        $key.DeleteValue($entryName,$true)
        $key.Flush()
        $status = if (Read-Entry $key) {'RemovalUnverified'} else {'DisableVerified'}
    } else {
        $original = Read-ProtectedRecord $backup
        $current = Read-Entry $key
        if ($current) {
            $status = if (Test-ExactEntry $current $original.entry) {'OriginalAlreadyPresent'} else {'RestoreConflict'}
        } else {
            $key.SetValue($entryName,$original.entry.value,[Microsoft.Win32.RegistryValueKind]$original.entry.kind)
            $key.Flush()
            $status = if (Test-ExactEntry (Read-Entry $key) $original.entry) {'RestoreVerified'} else {'RestoreUnverified'}
        }
    }
    [pscustomobject]@{status=$status; id=$Id}
} finally {
    if ($key) { $key.Dispose() }
    $lock.Dispose()
}

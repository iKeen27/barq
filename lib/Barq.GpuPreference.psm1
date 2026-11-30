#requires -Version 5.1
Set-StrictMode -Version 2

function Read-BarqGpuPreference([Microsoft.Win32.RegistryKey]$Hive,[string]$KeyPath,[string]$Target) {
    $key = $Hive.OpenSubKey($KeyPath,$false)
    try {
        if (!$key -or $Target -notin $key.GetValueNames()) {
            return [pscustomobject]@{preference='WindowsDefault'; token='Absent'; raw=$null}
        }
        if ($key.GetValueKind($Target) -ne [Microsoft.Win32.RegistryValueKind]::String) {
            return [pscustomobject]@{preference='Unknown'; token=$null; raw=$null}
        }
        $raw = [string]$key.GetValue($Target)
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $token = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::Unicode.GetBytes($raw))).Replace('-','')
        } finally { $sha.Dispose() }
        $matchesGpu = @($raw -split ';' | Where-Object { $_ -match '^\s*GpuPreference\s*(=|$)' })
        $preference = 'Unknown'
        if (!$matchesGpu.Count) { $preference = 'WindowsDefault' }
        if ($matchesGpu.Count -eq 1) {
            switch ($matchesGpu[0]) {
                'GpuPreference=0' { $preference = 'WindowsDefault' }
                'GpuPreference=1' { $preference = 'PowerSaving' }
                'GpuPreference=2' { $preference = 'HighPerformance' }
            }
        }
        return [pscustomobject]@{preference=$preference; token=$token; raw=$raw}
    } finally { if ($key) { $key.Dispose() } }
}

function Get-BarqHighPerformanceValue($Raw) {
    if ([string]::IsNullOrEmpty($Raw)) { return 'GpuPreference=2;' }
    if ($Raw -match '(?i)(^|;)GpuPreference=[012](?=;|$)') {
        return [regex]::Replace($Raw,'(?i)(^|;)GpuPreference=[012](?=;|$)','$1GpuPreference=2')
    }
    if ($Raw.EndsWith(';')) { return $Raw + 'GpuPreference=2;' }
    return "$Raw;GpuPreference=2;"
}

function Invoke-BarqGpuPreference {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('Apply','Restore')][string]$Action,
        [Parameter(Mandatory)][Microsoft.Win32.RegistryKey]$Hive,
        [Parameter(Mandatory)][string]$KeyPath,
        [Parameter(Mandatory)][string]$RecoveryRoot,
        [string]$Target,
        [string]$Expected,
        [string[]]$RecoveryFiles
    )
    $ErrorActionPreference = 'Stop'
    $backup = Join-Path $RecoveryRoot 'Original.bin'
    if ($Action -eq 'Restore' -and ![IO.File]::Exists($backup)) { return 'GraphicsNoRecovery' }
    Add-Type -AssemblyName System.Security
    $null = [IO.Directory]::CreateDirectory($RecoveryRoot)
    $lock = [IO.File]::Open((Join-Path $RecoveryRoot 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
        if ($Action -eq 'Apply') {
            if ([IO.File]::Exists($backup)) { return 'GraphicsRestoreFirst' }
            $current = Read-BarqGpuPreference $Hive $KeyPath $Target
            if ($current.token -cne $Expected -or $current.preference -eq 'Unknown' -or ([string]$current.raw).Length -gt 8192) {
                return 'GraphicsChanged'
            }
            if ($current.preference -eq 'HighPerformance') { return 'GraphicsAlreadySet' }
            $desired = Get-BarqHighPerformanceValue $current.raw
            foreach ($source in $RecoveryFiles) {
                $name = [IO.Path]::GetFileName($source)
                $folder = if ($name.EndsWith('.psm1')) { Join-Path $RecoveryRoot 'lib' } else { $RecoveryRoot }
                $null = [IO.Directory]::CreateDirectory($folder)
                $destination = Join-Path $folder $name
                if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
                if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) {
                    throw 'The independent graphics recovery copy could not be verified.'
                }
            }
            $record = @{schema=1; machine=$machine; key=$KeyPath; target=$Target; original=$current.raw; applied=$desired}
            $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
            $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
            $temp = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
            try {
                $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
                [IO.File]::Move($temp,$backup)
            } finally { [IO.File]::Delete($temp) }
        } else {
            if (![IO.File]::Exists($backup)) { return 'GraphicsNoRecovery' }
            if ([IO.FileInfo]::new($backup).Length -gt 131072) { throw 'Invalid graphics recovery file.' }
            $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
            $record = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString($bytes))
            if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.key -cne $KeyPath -or
                $record.target -isnot [string] -or $record.target -notmatch '^[A-Za-z]:\\.+\\FortniteClient-Win64-Shipping\.exe$' -or
                ($null -ne $record.original -and $record.original -isnot [string]) -or $record.applied -isnot [string] -or
                $record.applied -cne (Get-BarqHighPerformanceValue $record.original)) { throw 'Invalid graphics recovery record.' }
            $Target = $record.target
            $current = Read-BarqGpuPreference $Hive $KeyPath $Target
            if (!$current.token -or ($current.raw -cne $record.original -and $current.raw -cne $record.applied)) {
                return 'GraphicsChanged'
            }
            $desired = $record.original
        }
        if ((Read-BarqGpuPreference $Hive $KeyPath $Target).token -cne $current.token) { return 'GraphicsChanged' }
        if ($current.raw -cne $desired) {
            $key = $Hive.CreateSubKey($KeyPath)
            try {
                if ($null -eq $desired) { $key.DeleteValue($Target,$false) }
                else { $key.SetValue($Target,$desired,[Microsoft.Win32.RegistryValueKind]::String) }
                $key.Flush()
            } finally { $key.Dispose() }
        }
        $verified = Read-BarqGpuPreference $Hive $KeyPath $Target
        if (!$verified.token -or $verified.raw -cne $desired) { throw 'Graphics preference verification failed.' }
        if ($Action -eq 'Apply') { return 'GraphicsApplied' }
        [IO.File]::Move($backup,(Join-Path $RecoveryRoot "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return 'GraphicsRestored'
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Read-BarqGpuPreference,Invoke-BarqGpuPreference

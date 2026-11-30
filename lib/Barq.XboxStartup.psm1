#requires -Version 5.1
Set-StrictMode -Version 2

function Read-BarqXboxState([Microsoft.Win32.RegistryKey]$Hive,[string]$KeyPath) {
    $key = $Hive.OpenSubKey($KeyPath,$false)
    try {
        if (!$key -or 'State' -notin $key.GetValueNames()) { return 'XboxStartupUnconfigured' }
        if ($key.GetValueKind('State') -eq [Microsoft.Win32.RegistryValueKind]::DWord) {
            switch ($key.GetValue('State')) {
                0 { return 'XboxStartupOff' }
                1 { return 'XboxStartupOffByUser' }
                2 { return 'XboxStartupOn' }
                3 { return 'XboxStartupOffByPolicy' }
                4 { return 'XboxStartupOnByPolicy' }
            }
        }
        return 'XboxStartupUnknown'
    } finally { if ($key) { $key.Dispose() } }
}

function Invoke-BarqXboxStartup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('Disable','Restore')][string]$Action,
        [Parameter(Mandatory)][Microsoft.Win32.RegistryKey]$Hive,
        [Parameter(Mandatory)][string]$KeyPath,
        [Parameter(Mandatory)][string]$RecoveryRoot,
        [string[]]$RecoveryFiles
    )
    $ErrorActionPreference = 'Stop'
    $backup = Join-Path $RecoveryRoot 'Original.bin'
    if ($Action -eq 'Restore' -and ![IO.File]::Exists($backup)) { return 'XboxStartupNoRecovery' }
    Add-Type -AssemblyName System.Security
    $null = [IO.Directory]::CreateDirectory($RecoveryRoot)
    $lock = [IO.File]::Open((Join-Path $RecoveryRoot 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $current = Read-BarqXboxState $Hive $KeyPath
        $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
        if ($Action -eq 'Disable') {
            if ([IO.File]::Exists($backup)) { return 'XboxStartupRestoreFirst' }
            if ($current -cne 'XboxStartupOn') { return 'XboxStartupChanged' }
            $expected = 'XboxStartupOffByUser'
            $target = 1
            foreach ($source in $RecoveryFiles) {
                $name = [IO.Path]::GetFileName($source)
                $folder = if ($name.EndsWith('.psm1')) { Join-Path $RecoveryRoot 'lib' } else { $RecoveryRoot }
                $null = [IO.Directory]::CreateDirectory($folder)
                $destination = Join-Path $folder $name
                if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
                if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) {
                    throw 'Could not verify the independent Xbox Startup recovery copy.'
                }
            }
            $record = @{schema=1; machine=$machine; key=$KeyPath; original=2; applied=1}
            $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
            $protected = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
            $temp = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
            try {
                $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try { $stream.Write($protected,0,$protected.Length); $stream.Flush($true) } finally { $stream.Dispose() }
                [IO.File]::Move($temp,$backup)
            } finally { [IO.File]::Delete($temp) }
        } else {
            if (![IO.File]::Exists($backup)) { return 'XboxStartupNoRecovery' }
            if ([IO.FileInfo]::new($backup).Length -gt 8192) { throw 'Invalid Xbox Startup recovery record.' }
            $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
            $record = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString($bytes))
            if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.key -cne $KeyPath -or
                $record.original -ne 2 -or $record.applied -ne 1) { throw 'Invalid Xbox Startup recovery record.' }
            if ($current -cnotin 'XboxStartupOn','XboxStartupOffByUser') { return 'XboxStartupChanged' }
            $expected = 'XboxStartupOn'
            $target = 2
        }
        if ((Read-BarqXboxState $Hive $KeyPath) -cne $current) { return 'XboxStartupChanged' }
        if ($current -cne $expected) {
            $key = $Hive.OpenSubKey($KeyPath,$true)
            if (!$key) { return 'XboxStartupChanged' }
            try {
                $key.SetValue('State',$target,[Microsoft.Win32.RegistryValueKind]::DWord)
                $key.Flush()
            } finally { $key.Dispose() }
        }
        if ((Read-BarqXboxState $Hive $KeyPath) -cne $expected) { throw 'Xbox Startup state verification failed.' }
        if ($Action -eq 'Disable') { return 'XboxStartupDisabled' }
        [IO.File]::Move($backup,(Join-Path $RecoveryRoot "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return 'XboxStartupRestored'
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Read-BarqXboxState,Invoke-BarqXboxStartup

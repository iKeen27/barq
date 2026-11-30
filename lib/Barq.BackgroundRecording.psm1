#requires -Version 5.1
Set-StrictMode -Version 2

function Read-BarqCaptureFlag([Microsoft.Win32.RegistryKey]$Hive,[string]$Path,[string]$Name) {
    $key = $null
    try {
        $key = $Hive.OpenSubKey($Path,$false)
        if (!$key -or $Name -notin $key.GetValueNames()) { return 'Unconfigured' }
        if ($key.GetValueKind($Name) -ne [Microsoft.Win32.RegistryValueKind]::DWord) { return 'Unknown' }
        switch ($key.GetValue($Name)) {
            0 { return 'Off' }
            1 { return 'On' }
            default { return 'Unknown' }
        }
    } catch [UnauthorizedAccessException] { return 'Unknown' }
    catch [Security.SecurityException] { return 'Unknown' }
    finally { if ($key) { $key.Dispose() } }
}

function Invoke-BarqBackgroundRecording {
    param(
        [ValidateSet('Disable','Restore')][string]$Action,
        [Microsoft.Win32.RegistryKey]$UserHive,[string]$PreferencePath,[string]$GameRecordingPath,
        [Microsoft.Win32.RegistryKey]$PolicyHive,[string]$PolicyPath,
        [string]$RecoveryRoot,[string[]]$RecoveryFiles
    )
    $ErrorActionPreference = 'Stop'
    $flag = 'HistoricalCaptureEnabled'
    $backup = Join-Path $RecoveryRoot 'Original.bin'
    if ($Action -eq 'Restore' -and ![IO.File]::Exists($backup)) { return 'RecordingNoRecovery' }
    Add-Type -AssemblyName System.Security
    $null = [IO.Directory]::CreateDirectory($RecoveryRoot)
    $lock = [IO.File]::Open((Join-Path $RecoveryRoot 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $current = Read-BarqCaptureFlag $UserHive $PreferencePath $flag
        if ((Read-BarqCaptureFlag $PolicyHive $PolicyPath 'AllowGameDVR') -cnotin 'On','Unconfigured' -or
            (Read-BarqCaptureFlag $UserHive $GameRecordingPath 'GameDVR_Enabled') -cnotin 'On','Unconfigured') { return 'RecordingChanged' }
        $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
        if ($Action -eq 'Disable') {
            if ([IO.File]::Exists($backup)) { return 'RecordingRestoreFirst' }
            if ($current -cne 'On') { return 'RecordingChanged' }
            $target = 0
            $expected = 'Off'
            foreach ($source in $RecoveryFiles) {
                $name = [IO.Path]::GetFileName($source)
                $folder = if ($name.EndsWith('.psm1')) { Join-Path $RecoveryRoot 'lib' } else { $RecoveryRoot }
                $null = [IO.Directory]::CreateDirectory($folder)
                $destination = Join-Path $folder $name
                if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
                if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) {
                    throw 'Could not verify the independent recording recovery copy.'
                }
            }
            $record = @{schema=1; machine=$machine; key=$PreferencePath; original=1; applied=0}
            $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
            $protected = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
            $temp = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
            try {
                $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try { $stream.Write($protected,0,$protected.Length); $stream.Flush($true) } finally { $stream.Dispose() }
                [IO.File]::Move($temp,$backup)
            } finally { [IO.File]::Delete($temp) }
        } else {
            if (![IO.File]::Exists($backup)) { return 'RecordingNoRecovery' }
            if ([IO.FileInfo]::new($backup).Length -gt 8192) { throw 'Invalid recording recovery record.' }
            $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
            $record = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString($bytes))
            if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.key -cne $PreferencePath -or
                $record.original -ne 1 -or $record.applied -ne 0) { throw 'Invalid recording recovery record.' }
            if ($current -cnotin 'On','Off') { return 'RecordingChanged' }
            $target = 1
            $expected = 'On'
        }
        if ((Read-BarqCaptureFlag $UserHive $PreferencePath $flag) -cne $current -or
            (Read-BarqCaptureFlag $PolicyHive $PolicyPath 'AllowGameDVR') -cnotin 'On','Unconfigured' -or
            (Read-BarqCaptureFlag $UserHive $GameRecordingPath 'GameDVR_Enabled') -cnotin 'On','Unconfigured') { return 'RecordingChanged' }
        if ($current -cne $expected) {
            $key = $UserHive.OpenSubKey($PreferencePath,$true)
            if (!$key) { return 'RecordingChanged' }
            try {
                $key.SetValue($flag,$target,[Microsoft.Win32.RegistryValueKind]::DWord)
                $key.Flush()
            } finally { $key.Dispose() }
        }
        if ((Read-BarqCaptureFlag $UserHive $PreferencePath $flag) -cne $expected) { throw 'Recording preference verification failed.' }
        if ($Action -eq 'Disable') { return 'RecordingDisabled' }
        [IO.File]::Move($backup,(Join-Path $RecoveryRoot "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return 'RecordingRestored'
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Read-BarqCaptureFlag,Invoke-BarqBackgroundRecording

#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('PcieAc','PcieDc','PointerPrecision')][string]$Id,
    [ValidateSet('Inspect','Apply','Restore')][string]$Action='Inspect',
    [string]$Expected,
    [Nullable[int]]$Desired
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\GamingRecovery\$Id"
$backup = Join-Path $root 'Original.bin'
$build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild)
$approved = $build -in 26100,26200 -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64' -and
    (Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions' -Name ProductType) -ceq 'WinNT'
$powercfg = Join-Path ([Environment]::SystemDirectory) 'powercfg.exe'
$subgroup = [guid]'501a4d13-42af-4429-9fd1-a8218c268e20'
$pcie = [guid]'ee12f906-d277-404b-b6da-e5fa1a576df5'
$battery = $Id -eq 'PcieDc'

if (!('Barq.GamingNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Barq {
    public static class GamingNative {
        [DllImport("user32.dll", EntryPoint="SystemParametersInfoW", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool Mouse(uint action, uint parameter, [In, Out] int[] values, uint flags);
        [DllImport("powrprof.dll")]
        public static extern uint PowerReadACValueIndex(IntPtr root, ref Guid scheme, ref Guid group, ref Guid setting, out uint value);
        [DllImport("powrprof.dll")]
        public static extern uint PowerReadDCValueIndex(IntPtr root, ref Guid scheme, ref Guid group, ref Guid setting, out uint value);
        [DllImport("powrprof.dll")]
        public static extern uint PowerWriteACValueIndex(IntPtr root, ref Guid scheme, ref Guid group, ref Guid setting, uint value);
        [DllImport("powrprof.dll")]
        public static extern uint PowerWriteDCValueIndex(IntPtr root, ref Guid scheme, ref Guid group, ref Guid setting, uint value);
        [DllImport("powrprof.dll")]
        public static extern uint PowerSettingAccessCheck(uint accessor, ref Guid setting);
        [StructLayout(LayoutKind.Sequential)]
        public struct PowerStatus {
            public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag;
            public uint BatteryLifeTime, BatteryFullLifeTime;
        }
        [DllImport("kernel32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetSystemPowerStatus(out PowerStatus status);
    }
}
'@
}

function Get-ActiveScheme {
    $line = (& $powercfg /getactivescheme) -join " "
    $match = [regex]::Match($line,'(?i)\b[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\b')
    if ($LASTEXITCODE -ne 0 -or !$match.Success) { throw 'Active power scheme unavailable.' }
    return ([guid]$match.Value).ToString()
}

function Get-SettingState([string]$Scheme) {
    if ($Id -eq 'PointerPrecision') {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Control Panel\Mouse')
        if (!$key) { return }
        try {
            $stored = @(foreach ($name in 'MouseThreshold1','MouseThreshold2','MouseSpeed') {
                if ($name -cnotin $key.GetValueNames() -or $key.GetValueKind($name) -ne 'String') { return }
                $value = $key.GetValue($name)
                if ($value -cnotmatch '^(0|[1-9][0-9]{0,8})$') { return }
                [int]$value
            })
        } finally { $key.Dispose() }
        $runtime = [int[]]::new(3)
        if (![Barq.GamingNative]::Mouse(3,0,$runtime,0) -or
            ($runtime -join ',') -cne ($stored -join ',') -or $runtime[2] -notin 0,1,2) { return }
        return [pscustomobject]@{target='Mouse'; value=($runtime -join ','); display=[int]($runtime[2] -ne 0)}
    }
    if ($battery) {
        $status = New-Object 'Barq.GamingNative+PowerStatus'
        if (![Barq.GamingNative]::GetSystemPowerStatus([ref]$status) -or
            $status.BatteryFlag -eq 255 -or ($status.BatteryFlag -band 128)) { return }
    }
    if (!$Scheme) { $Scheme = Get-ActiveScheme }
    $schemeGuid = [guid]$Scheme
    $index = [uint32]0
    $result = if ($battery) {
        [Barq.GamingNative]::PowerReadDCValueIndex([IntPtr]::Zero,[ref]$schemeGuid,[ref]$subgroup,[ref]$pcie,[ref]$index)
    } else {
        [Barq.GamingNative]::PowerReadACValueIndex([IntPtr]::Zero,[ref]$schemeGuid,[ref]$subgroup,[ref]$pcie,[ref]$index)
    }
    if ($result -eq 0 -and $index -in 0,1,2) {
        [pscustomobject]@{target=$Scheme; value=[string]$index; display=[int]$index}
    }
}

function Test-SettingAccess {
    $Id -eq 'PointerPrecision' -or
        [Barq.GamingNative]::PowerSettingAccessCheck([uint32]$battery,[ref]$pcie) -eq 0
}

function Set-SettingState([string]$Target,[string]$Value) {
    if ($Id -eq 'PointerPrecision') {
        if (![Barq.GamingNative]::Mouse(4,0,[int[]]($Value.Split(',')),3)) { throw 'Windows declined the pointer setting.' }
        return
    }
    $scheme = [guid]$Target
    $result = if ($battery) {
        [Barq.GamingNative]::PowerWriteDCValueIndex([IntPtr]::Zero,[ref]$scheme,[ref]$subgroup,[ref]$pcie,[uint32]$Value)
    } else {
        [Barq.GamingNative]::PowerWriteACValueIndex([IntPtr]::Zero,[ref]$scheme,[ref]$subgroup,[ref]$pcie,[uint32]$Value)
    }
    if ($result -eq 5) { throw [UnauthorizedAccessException]::new('Windows denied the power setting write.') }
    if ($result -ne 0) { throw "Power setting write failed ($result)." }
    if ((Get-ActiveScheme) -ceq $Target) {
        & $powercfg /setactive $Target | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'The saved setting could not be reactivated.' }
    }
}

function Read-Recovery {
    Add-Type -AssemblyName System.Security
    if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid gaming recovery size.' }
    $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
    $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    $valid = if ($Id -eq 'PointerPrecision') {
        $record.target -ceq 'Mouse' -and $record.original -cmatch '^\d{1,9},\d{1,9},[012]$' -and $record.applied -cin '0,0,0','6,10,1'
    } else { [guid]$record.target -ne [guid]::Empty -and $record.original -cin '0','1','2' -and $record.applied -cin '0','1','2' }
    if (!$valid -or $record.schema -ne 1 -or $record.id -cne $Id -or $record.original -ceq $record.applied -or
        $record.machine -cne (Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid)) {
        throw 'Gaming recovery does not match this setting or machine.'
    }
    return $record
}

function Save-Recovery($State,[string]$Value) {
    Add-Type -AssemblyName System.Security
    $copy = Join-Path $root 'GamingSetting.ps1'
    if ($PSCommandPath -ine $copy) { [IO.File]::Copy($PSCommandPath,$copy,$true) }
    if ((Get-FileHash -LiteralPath $PSCommandPath).Hash -cne (Get-FileHash -LiteralPath $copy).Hash) {
        throw 'Could not verify the independent gaming recovery script.'
    }
    $record = @{schema=1; id=$Id; target=$State.target; original=$State.value; applied=$Value
        machine=(Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid)}
    $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
    $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
    $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        [IO.File]::Move($temporary,$backup)
    } finally { [IO.File]::Delete($temporary) }
}

$saved = [IO.File]::Exists($backup)
if ($Action -eq 'Inspect') {
    $record = if ($saved) { Read-Recovery }
    $state = if ($approved) { Get-SettingState $(if ($record) {$record.target}) }
    $allowed = $null -ne $state -and (Test-SettingAccess)
    return [pscustomobject]@{state=$state; hasRecovery=$saved; canApply=($allowed -and !$saved)
        canRestore=($allowed -and $saved -and $state.value -cin $record.original,$record.applied)
        token=$(if ($state) { "$($state.target):$($state.value)" })
        reason=$(if (!$approved) {'TweakUnsupportedWindows'} elseif (!$state) {'TweakUnknownState'}
            elseif (!$allowed) {'PowerPlanRestricted'} elseif ($saved -and $state.value -cnotin $record.original,$record.applied) {'TweakExternalChange'})}
}
if (!$approved) { throw 'This setting requires a target Windows 11 build.' }
if ($Action -eq 'Restore' -and !$saved) { return [pscustomobject]@{status='TweakNoRecovery'} }
if ($Action -eq 'Apply' -and (!$Expected -or $null -eq $Desired -or $Desired -notin $(if ($Id -eq 'PointerPrecision') {0,1} else {0,1,2}))) {
    throw 'An explicit supported value and a fresh preview are required.'
}
if (!$PSCmdlet.ShouldProcess($Id,$Action)) { return }
$null = [IO.Directory]::CreateDirectory($root)
$lock = [IO.File]::Open((Join-Path $root 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $saved = [IO.File]::Exists($backup)
    if ($Action -eq 'Restore' -and !$saved) { return [pscustomobject]@{status='TweakNoRecovery'} }
    $record = if ($saved) { Read-Recovery }
    $state = Get-SettingState $(if ($Action -eq 'Restore' -and $record) {$record.target})
    if (!$state -or !(Test-SettingAccess)) { return [pscustomobject]@{status='TweakUnknownState'} }
    if ($Action -eq 'Apply') {
        if ("$($state.target):$($state.value)" -cne $Expected) { return [pscustomobject]@{status='TweakExternalChange'} }
        if ($state.display -eq $Desired) { return [pscustomobject]@{status='TweakAlreadySet'} }
        if ($saved) { return [pscustomobject]@{status='PowerPlanRestoreFirst'} }
        $target = if ($Id -ne 'PointerPrecision') { [string]$Desired } elseif ($Desired -eq 1) { '6,10,1' } else { '0,0,0' }
        Save-Recovery $state $target
    } else {
        if ($state.value -cnotin $record.original,$record.applied) { return [pscustomobject]@{status='TweakExternalChange'} }
        $target = $record.original
    }
    $fresh = Get-SettingState $(if ($Action -eq 'Restore') {$state.target})
    if (!$fresh -or $fresh.target -cne $state.target -or $fresh.value -cne $state.value) {
        return [pscustomobject]@{status='TweakExternalChange'}
    }
    if ($state.value -cne $target) { Set-SettingState $state.target $target }
    $verified = Get-SettingState $state.target
    if (!$verified -or $verified.value -cne $target) { throw 'The setting could not be verified after the write.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status='TweakRestored'}
    }
    return [pscustomobject]@{status='TweakStored'}
} finally { $lock.Dispose() }

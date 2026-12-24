#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('PcieAc','PcieDc','DisplayTimeoutAc','DisplayTimeoutDc','PointerPrecision','SysMain','Mpo')][string]$Id,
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
$displayTimeout = $Id -in 'DisplayTimeoutAc','DisplayTimeoutDc'
$displayChoices = 0,60,300,600,900,1800,3600
$subgroup = [guid]$(if ($displayTimeout) {'7516b95f-f776-4464-8c53-06167f40cc99'} else {'501a4d13-42af-4429-9fd1-a8218c268e20'})
$powerSetting = [guid]$(if ($displayTimeout) {'3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e'} else {'ee12f906-d277-404b-b6da-e5fa1a576df5'})
$battery = $Id -in 'PcieDc','DisplayTimeoutDc'
$sysMain = $Id -eq 'SysMain'
$mpo = $Id -eq 'Mpo'
$mpoRegistryPath = 'SOFTWARE\Microsoft\Windows\Dwm'
$mpoValue = 'OverlayTestMode'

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

        [DllImport("advapi32.dll", CharSet=CharSet.Unicode)]
        private static extern IntPtr OpenSCManager(string machine, string database, uint access);
        [DllImport("advapi32.dll", CharSet=CharSet.Unicode)]
        private static extern IntPtr OpenService(IntPtr manager, string name, uint access);
        [DllImport("advapi32.dll", EntryPoint="QueryServiceConfig2W", SetLastError=true)]
        private static extern bool QueryServiceConfig2(IntPtr service, uint level, IntPtr buffer, uint size, out uint needed);
        [DllImport("advapi32.dll")]
        private static extern bool CloseServiceHandle(IntPtr handle);

        public static bool CanManageSysMain() {
            const uint ScManagerConnect = 1;
            const uint ServiceQueryConfigStartStop = 0x31;
            const uint TriggerInfo = 8;
            const int InsufficientBuffer = 122;
            IntPtr manager = OpenSCManager(null, null, ScManagerConnect);
            if (manager == IntPtr.Zero) return false;
            try {
                IntPtr service = OpenService(manager, "SysMain", ServiceQueryConfigStartStop);
                if (service == IntPtr.Zero) return false;
                try {
                    uint size;
                    if (QueryServiceConfig2(service, TriggerInfo, IntPtr.Zero, 0, out size) ||
                        Marshal.GetLastWin32Error() != InsufficientBuffer || size < sizeof(int) || size > 65536) return false;
                    IntPtr buffer = Marshal.AllocHGlobal((int)size);
                    try {
                        uint needed;
                        return QueryServiceConfig2(service, TriggerInfo, buffer, size, out needed) && Marshal.ReadInt32(buffer) == 0;
                    } finally { Marshal.FreeHGlobal(buffer); }
                } finally { CloseServiceHandle(service); }
            } finally { CloseServiceHandle(manager); }
        }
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

function Get-SysMainState {
    $keyPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\SysMain'
    $service = Get-Service -Name SysMain -ErrorAction SilentlyContinue
    if (!$service) { return }
    try {
        if ($service.Status -notin 'Running','Stopped') { return }
        if ($service.Status -eq 'Running' -and !$service.CanStop) { return }
        if (@($service.DependentServices | Where-Object Status -ne 'Stopped').Count -or
            @($service.ServicesDependedOn | Where-Object Status -ne 'Running').Count) { return }
        $config = Get-ItemProperty -LiteralPath $keyPath
        $parameters = Get-ItemProperty -LiteralPath (Join-Path $keyPath 'Parameters')
        if (@('Type','Start','ObjectName','ImagePath' | Where-Object { !$config.PSObject.Properties[$_] }).Count -or
            !$parameters.PSObject.Properties['ServiceDll']) { return }
        $group = $config.PSObject.Properties['DependOnGroup']
        $delayed = $config.PSObject.Properties['DelayedAutoStart']
        $system = [Environment]::SystemDirectory
        $hostPattern = '^"?' + [regex]::Escape((Join-Path $system 'svchost.exe')) + '"? -k LocalSystemNetworkRestricted(?: -p)?$'
        if ($config.Type -ne 32 -or $config.Start -notin 2,3 -or $config.ObjectName -ine 'LocalSystem' -or
            [Environment]::ExpandEnvironmentVariables($config.ImagePath) -notmatch $hostPattern -or
            [Environment]::ExpandEnvironmentVariables($parameters.ServiceDll) -ine (Join-Path $system 'sysmain.dll') -or
            ![IO.File]::Exists((Join-Path $system 'sysmain.dll')) -or ($group -and $group.Value)) { return }
        $fingerprint = [ordered]@{
            start=$config.Start; delayed=$(if ($delayed) { $delayed.Value })
            image=$config.ImagePath; dll=$parameters.ServiceDll; account=$config.ObjectName
            depends=@($service.ServicesDependedOn | ForEach-Object ServiceName | Sort-Object)
            dependents=@($service.DependentServices | ForEach-Object ServiceName | Sort-Object)
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes(($fingerprint | ConvertTo-Json -Compress))
            $digest = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')
        } finally { $sha.Dispose() }
        $value = [int]($service.Status -eq 'Running')
        [pscustomobject]@{target="SysMain:$digest"; value=[string]$value; display=$value}
    } catch [UnauthorizedAccessException] {
        return
    } catch [Security.SecurityException] {
        return
    } finally { $service.Dispose() }
}

function Get-SettingState([string]$Scheme) {
    if ($sysMain) { return Get-SysMainState }
    if ($mpo) {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($mpoRegistryPath)
        if (!$key) { return }
        try {
            if ($mpoValue -notin $key.GetValueNames()) {
                return [pscustomobject]@{target='DwmOverlayTestMode'; value='Absent'; display=1}
            }
            if ($key.GetValueKind($mpoValue) -eq 'DWord' -and $key.GetValue($mpoValue) -eq 5) {
                return [pscustomobject]@{target='DwmOverlayTestMode'; value='5'; display=0}
            }
        } finally { $key.Dispose() }
        return
    }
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
    if (!$Scheme -or $displayTimeout) { $Scheme = Get-ActiveScheme }
    $schemeGuid = [guid]$Scheme
    $index = [uint32]0
    $result = if ($battery) {
        [Barq.GamingNative]::PowerReadDCValueIndex([IntPtr]::Zero,[ref]$schemeGuid,[ref]$subgroup,[ref]$powerSetting,[ref]$index)
    } else {
        [Barq.GamingNative]::PowerReadACValueIndex([IntPtr]::Zero,[ref]$schemeGuid,[ref]$subgroup,[ref]$powerSetting,[ref]$index)
    }
    if ($result -eq 0 -and ($displayTimeout -or $index -in 0,1,2)) {
        [pscustomobject]@{target=$Scheme; value=[string]$index; display=$(if ($displayTimeout) {$index} else {[int]$index})}
    }
}

function Test-SettingAccess {
    if ($sysMain) { return [Barq.GamingNative]::CanManageSysMain() }
    if ($mpo) {
        try {
            $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($mpoRegistryPath,$true)
            if (!$key) { return $false }
            $key.Dispose()
            if ($Action -eq 'Restore' -or $saved) { return $true }
            $adapters = @(Get-CimInstance -ClassName Win32_VideoController -Filter "Status = 'OK'")
            return $adapters.Count -eq 1 -and $adapters[0].PNPDeviceID -like 'PCI\VEN_10DE&*' -and
                $adapters[0].DriverVersion -match '^\d+(?:\.\d+){3}$'
        } catch { return $false }
    }
    $Id -eq 'PointerPrecision' -or
        [Barq.GamingNative]::PowerSettingAccessCheck([uint32]$battery,[ref]$powerSetting) -eq 0
}

function Set-SettingState([string]$Target,[string]$Value) {
    if ($mpo) {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($mpoRegistryPath,$true)
        if (!$key) { throw 'The Windows DWM setting is unavailable.' }
        try {
            if ($Value -ceq 'Absent') { $key.DeleteValue($mpoValue,$true) }
            else { $key.SetValue($mpoValue,5,[Microsoft.Win32.RegistryValueKind]::DWord) }
            $key.Flush()
        } finally { $key.Dispose() }
        return
    }
    if ($sysMain) {
        $status = if ($Value -eq '0') { 'Stopped' } else { 'Running' }
        $operation = if ($status -eq 'Stopped') { 'stop' } else { 'start' }
        & (Join-Path ([Environment]::SystemDirectory) 'sc.exe') $operation SysMain | Out-Null
        if ($LASTEXITCODE -eq 5) { throw [UnauthorizedAccessException]::new('Windows denied access to SysMain.') }
        if ($LASTEXITCODE -ne 0) { throw "Windows refused the SysMain action ($LASTEXITCODE)." }
        $service = Get-Service -Name SysMain
        try { $service.WaitForStatus($status,[TimeSpan]::FromSeconds(5)) } finally { $service.Dispose() }
        return
    }
    if ($Id -eq 'PointerPrecision') {
        if (![Barq.GamingNative]::Mouse(4,0,[int[]]($Value.Split(',')),3)) { throw 'Windows declined the pointer setting.' }
        return
    }
    if ($displayTimeout -and (Get-ActiveScheme) -cne $Target) { throw 'The active plan changed before the display timeout write.' }
    $scheme = [guid]$Target
    $result = if ($battery) {
        [Barq.GamingNative]::PowerWriteDCValueIndex([IntPtr]::Zero,[ref]$scheme,[ref]$subgroup,[ref]$powerSetting,[uint32]$Value)
    } else {
        [Barq.GamingNative]::PowerWriteACValueIndex([IntPtr]::Zero,[ref]$scheme,[ref]$subgroup,[ref]$powerSetting,[uint32]$Value)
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
    } elseif ($sysMain) {
        $record.target -cmatch '^SysMain:[A-F0-9]{64}$' -and $record.original -ceq '1' -and $record.applied -ceq '0'
    } elseif ($mpo) {
        $record.target -ceq 'DwmOverlayTestMode' -and $record.original -ceq 'Absent' -and $record.applied -ceq '5'
    } elseif ($displayTimeout) {
        $seconds = [uint32]0
        [guid]$record.target -ne [guid]::Empty -and $record.original -is [string] -and
            $record.original -cmatch '^(0|[1-9][0-9]{0,9})$' -and [uint32]::TryParse($record.original,[ref]$seconds) -and
            $record.applied -is [string] -and $record.applied -cin @($displayChoices | ForEach-Object { [string]$_ })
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
    $changed = $saved -and $state -and ($state.target -cne $record.target -or $state.value -cnotin $record.original,$record.applied)
    $serviceSummary = if ($sysMain) {
        $service = Get-Service -Name SysMain -ErrorAction SilentlyContinue
        if ($service) { try { "$($service.Status) / $($service.StartType)" } finally { $service.Dispose() } }
    }
    return [pscustomobject]@{state=$state; hasRecovery=$saved; canApply=($allowed -and !$saved -and
            (!($sysMain -or $mpo) -or $state.display -eq 1))
        canRestore=($allowed -and $saved -and !$changed)
        token=$(if ($state) { "$($state.target):$($state.value)" })
        serviceSummary=$serviceSummary
        choices=$(if ($displayTimeout) { $displayChoices })
        originalSeconds=$(if ($displayTimeout -and $record) { [uint32]$record.original })
        reason=$(if (!$approved) {'TweakUnsupportedWindows'} elseif (!$state) {'TweakUnknownState'}
            elseif ($displayTimeout -and $saved -and $state.target -cne $record.target) {'DisplayTimeoutPlanChanged'}
            elseif ($changed) {'TweakExternalChange'}
            elseif ($displayTimeout -and !$allowed) {'DisplayTimeoutRestricted'}
            elseif (!$allowed) {if ($sysMain) {'SysMainRestricted'} elseif ($mpo) {'MpoRestricted'} else {'PowerPlanRestricted'}})}
}
if (!$approved) { throw 'This setting requires a target Windows 11 build.' }
if ($Action -eq 'Restore' -and !$saved) { return [pscustomobject]@{status='TweakNoRecovery'} }
$supportedValues = if ($displayTimeout) { $displayChoices } elseif ($sysMain -or $mpo) {0} elseif ($Id -eq 'PointerPrecision') {0,1} else {0,1,2}
if ($Action -eq 'Apply' -and (!$Expected -or $null -eq $Desired -or $Desired -notin $supportedValues)) {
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
    if (!$state) { return [pscustomobject]@{status='TweakUnknownState'} }
    if (!(Test-SettingAccess)) {
        return [pscustomobject]@{status=$(if ($displayTimeout) {'DisplayTimeoutRestricted'} else {'TweakUnknownState'})}
    }
    if ($Action -eq 'Apply') {
        if ("$($state.target):$($state.value)" -cne $Expected) { return [pscustomobject]@{status='TweakExternalChange'} }
        if ($state.display -eq $Desired) { return [pscustomobject]@{status='TweakAlreadySet'} }
        if ($saved) { return [pscustomobject]@{status='PowerPlanRestoreFirst'} }
        $target = if ($mpo) { '5' }
            elseif ($Id -ne 'PointerPrecision') { [string]$Desired }
            elseif ($Desired -eq 1) { '6,10,1' } else { '0,0,0' }
        Save-Recovery $state $target
    } else {
        if ($state.target -cne $record.target -or $state.value -cnotin $record.original,$record.applied) {
            return [pscustomobject]@{status='TweakExternalChange'}
        }
        $target = $record.original
    }
    $fresh = Get-SettingState $(if ($Action -eq 'Restore') {$state.target})
    if (!$fresh -or $fresh.target -cne $state.target -or $fresh.value -cne $state.value -or !(Test-SettingAccess)) {
        return [pscustomobject]@{status='TweakExternalChange'}
    }
    if ($state.value -cne $target) { Set-SettingState $state.target $target }
    $verified = Get-SettingState $state.target
    if (!$verified -or $verified.target -cne $state.target -or $verified.value -cne $target -or
        ($displayTimeout -and !(Test-SettingAccess))) { throw 'The setting could not be verified after the write.' }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status=$(if ($sysMain) {'SysMainRestored'} else {'TweakRestored'})}
    }
    return [pscustomobject]@{status=$(if ($sysMain) {'SysMainStopped'} else {'TweakStored'})}
} finally { $lock.Dispose() }

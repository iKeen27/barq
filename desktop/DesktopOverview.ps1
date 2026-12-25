#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('hardware','windows','registry','firmware')][string]$Section)

$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Inspect.psm1')

function New-Finding($Id,$Status,$Source,$Value=$null,$Type='',$Scope='device',$Unit='') {
    @{ id=$Id; status=$Status; source=$Source; value=$Value; type=$Type; scope=$Scope; unit=$Unit; at=[DateTimeOffset]::UtcNow.ToString('o') }
}

function Get-ReadFailure($Record) {
    if ($Record.CategoryInfo.Category -in 'PermissionDenied','SecurityError' -or $Record.Exception -is [UnauthorizedAccessException] -or
        $Record.FullyQualifiedErrorId -match 'AccessDenied|UnauthorizedAccess|80070005') { return 'denied' }
    if ($Record.FullyQualifiedErrorId -match 'PlatformNotSupported|NotSupported|InvalidClass|InvalidNamespace|80041010|8004100E') { return 'unavailable' }
    return 'failed'
}

function Read-Finding($Id,$Source,[scriptblock]$Read,$Type='String',$Unit='') {
    try {
        $value = & $Read
        if ($null -eq $value -or $value -is [string] -and [string]::IsNullOrWhiteSpace($value)) {
            return New-Finding $Id 'unavailable' $Source
        }
        New-Finding $Id 'read' $Source $value $Type 'device' $Unit
    } catch { New-Finding $Id (Get-ReadFailure $_) $Source }
}

function Read-RegistryFinding($Id,[Microsoft.Win32.RegistryHive]$Hive,$Path,$Name,$Scope) {
    $source = '{0}\{1}\{2}' -f $(if ($Hive -eq 'CurrentUser') {'HKCU'} else {'HKLM'}),$Path,$Name
    $root = $key = $null
    try {
        $root = [Microsoft.Win32.RegistryKey]::OpenBaseKey($Hive,'Registry64')
        $key = $root.OpenSubKey($Path,$false)
        if (!$key -or $Name -notin $key.GetValueNames()) { return New-Finding $Id 'absent' $source $null '' $Scope }
        $kind = $key.GetValueKind($Name).ToString()
        $value = $key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        New-Finding $Id 'read' $source $value $kind $Scope
    } catch { New-Finding $Id (Get-ReadFailure $_) $source $null '' $Scope }
    finally { if ($key) { $key.Dispose() }; if ($root) { $root.Dispose() } }
}

$identity = $null
$findings = @(switch ($Section) {
    'hardware' {
        $system = $null
        try { $system = Get-CimInstance -ClassName Win32_ComputerSystemProduct -Property Vendor,Name,UUID -OperationTimeoutSec 5 }
        catch { New-Finding 'model' (Get-ReadFailure $_) 'Win32_ComputerSystemProduct.Vendor, Name' }
        if ($system) {
            $uuid = [guid]::Empty
            if ([guid]::TryParse($system.UUID,[ref]$uuid) -and $uuid -ne [guid]::Empty -and $uuid.ToString() -ne 'ffffffff-ffff-ffff-ffff-ffffffffffff') { $identity = $uuid.ToString() }
            Read-Finding 'model' 'Win32_ComputerSystemProduct.Vendor, Name' { ('{0} {1}' -f $system.Vendor,$system.Name).Trim() }
        }
        Read-Finding 'cpu' 'Win32_Processor.Name' { @(Get-CimInstance Win32_Processor -Property Name -OperationTimeoutSec 5 | ForEach-Object { $_.Name.Trim() }) -join ', ' }
        Read-Finding 'memoryBytes' 'Win32_PhysicalMemory.Capacity' {
            $parts = @(Get-CimInstance Win32_PhysicalMemory -Property Capacity -OperationTimeoutSec 5)
            if ($parts.Count -and !@($parts | Where-Object { !$_.Capacity }).Count) { [uint64]($parts | Measure-Object Capacity -Sum).Sum }
        } 'UInt64' 'bytes'
        Read-Finding 'memorySpeed' 'Win32_PhysicalMemory.ConfiguredClockSpeed' {
            $parts = @(Get-CimInstance Win32_PhysicalMemory -Property ConfiguredClockSpeed -OperationTimeoutSec 5)
            if ($parts.Count -and !@($parts | Where-Object { !$_.ConfiguredClockSpeed }).Count) { @($parts.ConfiguredClockSpeed | Sort-Object) -join ', ' }
        } 'UInt32 per module' 'MHz'
    }
    'windows' {
        $os = Get-BarqInspect
        New-Finding 'build' 'read' 'Windows NT\CurrentVersion: UBR; Environment.OSVersion' (@($os.windowsBuild,$os.windowsRevision | Where-Object { $null -ne $_ }) -join '.') 'Build'
        New-Finding 'architecture' 'read' 'PROCESSOR_ARCHITECTURE / PROCESSOR_ARCHITEW6432' $os.architecture 'String'
        $planStatus = switch ($os.powerPlanStatus) { 'Observed' {'read'} 'AccessDenied' {'denied'} default {'unavailable'} }
        New-Finding 'powerPlan' $planStatus 'powercfg /getactivescheme' $os.powerPlan 'GUID'
    }
    'registry' {
        Read-RegistryFinding 'extensions' CurrentUser 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt' 'account'
        Read-RegistryFinding 'gameMode' CurrentUser 'Software\Microsoft\GameBar' 'AutoGameModeEnabled' 'account'
        Read-RegistryFinding 'gpuScheduling' LocalMachine 'SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode' 'device'
    }
    'firmware' {
        Read-Finding 'biosVersion' 'Win32_BIOS.SMBIOSBIOSVersion' { (Get-CimInstance Win32_BIOS -Property SMBIOSBIOSVersion -OperationTimeoutSec 5).SMBIOSBIOSVersion }
        Read-Finding 'secureBoot' 'Confirm-SecureBootUEFI' {
            try { Confirm-SecureBootUEFI -ErrorAction Stop }
            catch [UnauthorizedAccessException] {
                # The cmdlet needs an administrator. Windows also publishes the same state for everyone.
                [bool](Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -Name UEFISecureBootEnabled -ErrorAction Stop)
            }
        } 'Boolean'
        New-Finding 'memoryProfile' 'unavailable' 'XMP / EXPO profile state'
    }
})
ConvertTo-Json -InputObject @{ findings=$findings; identity=$identity } -Depth 8 -Compress

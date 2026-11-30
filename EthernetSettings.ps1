#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('EthernetEee','EthernetGreen','EthernetUltraLow','EthernetInterrupt')][string]$Id,
    [ValidateSet('Inspect','Stage','Apply','Restore')][string]$Action='Inspect',
    [string]$Expected,
    [string]$Desired,
    [guid]$AdapterGuid,
    [switch]$AtPhysicalConsole
)
$ErrorActionPreference = 'Stop'
$keywords = @{
    EthernetEee=@('*EEE','EEELinkAdvertisement','AdvancedEEE')
    EthernetGreen=@('GreenEthernet','EnableGreenEthernet')
    EthernetUltraLow=@('ULPMode','UltraLowPowerMode')
    EthernetInterrupt=@('*InterruptModeration')
}

function Test-LocalWriteSession {
    $build = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild
    $product = Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions' -Name ProductType
    if ($build -notin '26100','26200' -or $product -cne 'WinNT' -or
        [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or ![Environment]::UserInteractive) { return $false }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        if (!([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            return $false
        }
    } finally { $identity.Dispose() }
    if (!('Barq.EthernetConsole' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
namespace Barq {
    public static class EthernetConsole {
        [DllImport("kernel32.dll")]
        public static extern uint WTSGetActiveConsoleSessionId();
        [DllImport("user32.dll")]
        public static extern int GetSystemMetrics(int index);
    }
}
'@
    }
    $process = [Diagnostics.Process]::GetCurrentProcess()
    try {
        $console = [Barq.EthernetConsole]::WTSGetActiveConsoleSessionId()
        return $console -ne [uint32]::MaxValue -and $process.SessionId -eq $console -and
            [Barq.EthernetConsole]::GetSystemMetrics(0x1000) -eq 0 -and [Barq.EthernetConsole]::GetSystemMetrics(0x2001) -eq 0
    } finally { $process.Dispose() }
}

function Get-ConfirmedDriverKey([guid]$InterfaceGuid,[string]$Keyword,[string]$Current) {
    $classPath = 'SYSTEM\CurrentControlSet\Control\Class\{4D36E972-E325-11CE-BFC1-08002BE10318}'
    $class = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($classPath)
    if (!$class) { return }
    try {
        $matched = @(foreach ($name in $class.GetSubKeyNames()) {
            if ($name -notmatch '^\d{4}$') { continue }
            $key = $class.OpenSubKey($name)
            if (!$key) { continue }
            try {
                $candidate = [guid]::Empty
                if (![guid]::TryParse([string]$key.GetValue('NetCfgInstanceId'),[ref]$candidate) -or $candidate -ne $InterfaceGuid) { continue }
                $inf = [string]$key.GetValue('InfPath')
                $valid = $inf -and $Keyword -in $key.GetValueNames() -and
                    $key.GetValueKind($Keyword) -eq 'String' -and [string]$key.GetValue($Keyword) -ceq $Current
                [pscustomobject]@{key=$name; inf=$inf; valid=[bool]$valid}
            } finally { $key.Dispose() }
        })
        if ($matched.Count -eq 1 -and $matched[0].valid) { return $matched[0] }
    } finally { $class.Dispose() }
}

function Get-RecoveryFolder([guid]$InterfaceGuid) {
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\EthernetRecovery\$Id\$($InterfaceGuid.ToString())"
}

function Get-EthernetView {
    $eligible = @(Get-NetAdapter -Physical | Where-Object {
        $_.Status -eq 'Up' -and $_.HardwareInterface -and $_.InterfaceType -eq 6 -and
            $_.InterfaceGuid -and $_.DriverVersionString
    })
    $routes = @()
    try {
        $routes = @(Get-NetRoute -PolicyStore ActiveStore | Where-Object {
            $_.DestinationPrefix -in '0.0.0.0/0','::/0','0.0.0.0/1','128.0.0.0/1','::/1','8000::/1'
        } | Select-Object -ExpandProperty InterfaceIndex -Unique)
    } catch {}
    $routeKnown = $routes.Count -eq 1 -and $routes[0] -in $eligible.ifIndex
    $local = $false
    if ($routeKnown) {
        $eligible = @($eligible | Where-Object ifIndex -EQ $routes[0])
        try { $local = Test-LocalWriteSession } catch {}
    }

    $rows = @(foreach ($adapter in $eligible) {
        $properties = @(Get-NetAdapterAdvancedProperty -InterfaceDescription ([WildcardPattern]::Escape($adapter.InterfaceDescription)) |
            Where-Object RegistryKeyword -In $keywords[$Id])
        if ($properties.Count -ne 1) { continue }
        $property = $properties[0]
        $values = @($property.ValidRegistryValues)
        $labels = @($property.ValidDisplayValues)
        $current = @($property.RegistryValue)
        if ($current.Count -ne 1 -or $current[0] -notin $values -or $values.Count -lt 2 -or
            $values.Count -ne $labels.Count -or @($values | Sort-Object -Unique).Count -ne $values.Count) { continue }
        $options = @(for ($i = 0; $i -lt $values.Count; $i++) {
            [pscustomobject]@{value=[string]$values[$i]; label=[string]$labels[$i]}
        })
        $guid = ([guid]$adapter.InterfaceGuid).ToString()
        $driverKey = if ($local -and $property -is [Microsoft.Management.Infrastructure.CimInstance] -and
            $property.CimSystemProperties.ClassName -eq 'MSFT_NetAdapterAdvancedPropertySettingData' -and
            ($property.CimSystemProperties.Namespace -replace '\\','/') -eq 'root/StandardCimv2') {
            try { Get-ConfirmedDriverKey $guid $property.RegistryKeyword $current[0] }
            catch [UnauthorizedAccessException] {}
            catch [Security.SecurityException] {}
        }
        $identity = ConvertTo-Json -Compress -InputObject @(
            $guid,$adapter.DriverVersionString,$property.RegistryKeyword,$current[0],$values,$driverKey.key,$driverKey.inf
        )
        $hasRecovery = [IO.File]::Exists((Join-Path (Get-RecoveryFolder $guid) 'Original.bin'))
        [pscustomobject]@{adapter=$adapter.Name; description=$adapter.InterfaceDescription; guid=$guid
            driver=$adapter.DriverVersionString; property=$property.RegistryKeyword; displayName=$property.DisplayName
            current=[string]$current[0]; values=$options; token=$identity; driverKey=$driverKey
            propertyInstance=$property; hasRecovery=$hasRecovery
            canApply=([bool]$driverKey -and !$hasRecovery); canRestore=([bool]$driverKey -and $hasRecovery)}
    })
    return [pscustomobject]@{routeKnown=$routeKnown; rows=$rows}
}

function Read-EthernetRecovery([string]$Path,$Target) {
    if ([IO.FileInfo]::new($Path).Length -gt 4096) { throw 'Invalid Ethernet recovery record.' }
    $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($Path),$null,'CurrentUser')
    $saved = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    if ($saved.schema -ne 1 -or $saved.id -cne $Id -or $saved.guid -cne $Target.guid -or $saved.driver -cne $Target.driver -or
        $saved.keyword -cne $Target.property -or $saved.kind -cne 'String' -or $saved.driverKey -cne $Target.driverKey.key -or
        $saved.inf -cne $Target.driverKey.inf -or $saved.original -cnotin $Target.values.value -or $saved.applied -cnotin $Target.values.value -or
        $saved.original -ceq $saved.applied -or $saved.machine -cne $machine) { throw 'Ethernet recovery does not match the current driver or device.' }
    return $saved
}

function Save-EthernetRecovery($Target) {
    $copy = Join-Path $folder 'EthernetSettings.ps1'
    if ($PSCommandPath -ine $copy) { [IO.File]::Copy($PSCommandPath,$copy,$true) }
    if ((Get-FileHash -LiteralPath $PSCommandPath).Hash -cne (Get-FileHash -LiteralPath $copy).Hash) {
        throw 'Could not verify the independent Ethernet recovery script.'
    }
    $record = @{schema=1; id=$Id; guid=$Target.guid; driver=$Target.driver; keyword=$Target.property; kind='String'
        driverKey=$Target.driverKey.key; inf=$Target.driverKey.inf; original=$Target.current; applied=$Desired; machine=$machine}
    $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
    $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
    $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        [IO.File]::Move($temporary,$backup)
    } finally { [IO.File]::Delete($temporary) }
}

function Select-LocalEthernetRow {
    $selection = @((Get-EthernetView).rows | Where-Object { $_.guid -ceq $AdapterGuid.ToString() -and $_.driverKey })
    if ($selection.Count -eq 1) { return $selection[0] }
}

if ($Action -eq 'Inspect') { return Get-EthernetView }
if ($Action -in 'Apply','Restore') {
    if (!$AtPhysicalConsole -or $AdapterGuid -eq [guid]::Empty) { return [pscustomobject]@{status='EthernetLocalRequired'} }
    if ($Action -eq 'Apply' -and (!$Expected -or !$PSBoundParameters.ContainsKey('Desired'))) {
        throw 'Preview and select an advertised Ethernet value first.'
    }
    $choice = Select-LocalEthernetRow
    if (!$choice) { return [pscustomobject]@{status='EthernetLocalRequired'} }
    if (!$PSCmdlet.ShouldProcess($choice.adapter,"$Action $($choice.property) without restarting the adapter")) { return }
    Add-Type -AssemblyName System.Security
    $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
    $folder = Get-RecoveryFolder $AdapterGuid
    $backup = Join-Path $folder 'Original.bin'
    $null = [IO.Directory]::CreateDirectory($folder)
    $lock = [IO.File]::Open((Join-Path $folder 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $choice = Select-LocalEthernetRow
        if (!$choice -or ($Expected -and $choice.token -cne $Expected)) { return [pscustomobject]@{status='TweakExternalChange'} }
        if ($Action -eq 'Apply') {
            if ($Desired -cnotin $choice.values.value) { return [pscustomobject]@{status='TweakExternalChange'} }
            if ($Desired -ceq $choice.current) { return [pscustomobject]@{status='TweakAlreadySet'} }
            if ($choice.hasRecovery) { return [pscustomobject]@{status='EthernetRestoreFirst'} }
            $target = $Desired
            Save-EthernetRecovery $choice
        } else {
            if (!$choice.hasRecovery) { return [pscustomobject]@{status='TweakNoRecovery'} }
            $saved = Read-EthernetRecovery $backup $choice
            if ($choice.current -cnotin $saved.original,$saved.applied) { return [pscustomobject]@{status='TweakExternalChange'} }
            $target = $saved.original
        }
        if ($choice.current -cne $target) {
            $inboxModule = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\Modules\NetAdapter\NetAdapter.psd1'
            Import-Module -Name $inboxModule
        }
        $fresh = Select-LocalEthernetRow
        if (!$fresh -or $fresh.token -cne $choice.token) { return [pscustomobject]@{status='TweakExternalChange'} }
        if ($fresh.current -cne $target) {
            NetAdapter\Set-NetAdapterAdvancedProperty -InputObject $fresh.propertyInstance -RegistryValue $target -NoRestart -Confirm:$false | Out-Null
        }
        $verified = Select-LocalEthernetRow
        if (!$verified -or $verified.current -cne $target -or $verified.driver -cne $fresh.driver -or
            $verified.property -cne $fresh.property -or $verified.driverKey.key -cne $fresh.driverKey.key -or
            $verified.driverKey.inf -cne $fresh.driverKey.inf) { throw 'The stored Ethernet value could not be verified.' }
        if ($Action -eq 'Restore') {
            [IO.File]::Move($backup,(Join-Path $folder "Restored-$([guid]::NewGuid().ToString('N')).bin"))
            return [pscustomobject]@{status='EthernetOriginalStored'}
        }
        return [pscustomobject]@{status='EthernetValueStored'}
    } finally { $lock.Dispose() }
}

$rows = (Get-EthernetView).rows
$selection = @($rows | Where-Object token -CEQ $Expected)
if ($selection.Count -ne 1 -or $Desired -ceq $selection[0].current -or $Desired -cnotin $selection[0].values.value) {
    return [pscustomobject]@{status='TweakExternalChange'}
}
$choice = $selection[0]
$record = [ordered]@{
    schema=1; status='ManualLocalHandoff'; id=$Id
    adapter=$choice.adapter; description=$choice.description; interfaceGuid=$choice.guid; driverVersion=$choice.driver
    keyword=$choice.property; property=$choice.displayName; original=$choice.current; desired=$Desired
    originalLabel=($choice.values | Where-Object value -CEQ $choice.current).label
    desiredLabel=($choice.values | Where-Object value -CEQ $Desired).label
    instructions='Local console only. Recheck adapter GUID, driver version, keyword and original value before changing anything. Recover by selecting the original value only if the applied value is still present.'
}
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\EthernetHandoff'
$null = [IO.Directory]::CreateDirectory($root)
$file = Join-Path $root "$Id-$([guid]::NewGuid().ToString('N')).json"
[IO.File]::WriteAllText($file,($record | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
[pscustomobject]@{status='EthernetHandoffSaved'; path=$file}

#requires -Version 5.1
[CmdletBinding()]
param([string]$DataRoot)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Common.psm1')
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.HagsTracking.psm1')
if (!$DataRoot) { $DataRoot = Get-BarqDataRoot }

$override = $null
$overrideStatus = 'Unknown'
$key = $null
try {
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\GraphicsDrivers',$false)
    if ($key -and 'HwSchMode' -notin $key.GetValueNames()) { $overrideStatus = 'Absent' }
    elseif ($key -and $key.GetValueKind('HwSchMode') -eq [Microsoft.Win32.RegistryValueKind]::DWord) {
        $override = $key.GetValue('HwSchMode')
        $overrideStatus = 'Recorded'
    }
} catch {} finally { if ($key) { $key.Dispose() } }
$boot = $null
$build = $null
$machine = $null
try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $boot = $os.LastBootUpTime.ToUniversalTime().Ticks.ToString([Globalization.CultureInfo]::InvariantCulture)
    $revision = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name UBR
    $build = "$($os.BuildNumber).$revision"
    $id = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $machine = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($id))) }
    finally { $sha.Dispose() }
} catch {}
$result = [pscustomobject]@{status='Unavailable'; savedOverride=$override; overrideStatus=$overrideStatus; adapters=@();
    bootTime=$boot; windowsBuild=$build; machineToken=$machine; tracking=$null}
$directory = Join-Path ([IO.Path]::GetTempPath()) ('Barq-DxDiag-' + [guid]::NewGuid().ToString('N'))
$report = Join-Path $directory 'Display.xml'
$process = $null
try {
    $null = [IO.Directory]::CreateDirectory($directory)
    $tool = Join-Path ([Environment]::SystemDirectory) 'dxdiag.exe'
    $launch = [Diagnostics.ProcessStartInfo]::new($tool,('/whql:off /x "' + $report + '"'))
    $launch.UseShellExecute = $false
    $launch.CreateNoWindow = $true
    $launch.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
    $process = [Diagnostics.Process]::Start($launch)
    if (!$process.WaitForExit(30000)) {
        $result.status = 'TimedOut'
        throw [TimeoutException]::new('DxDiag timed out.')
    }
    if ($process.ExitCode -ne 0 -or ![IO.File]::Exists($report) -or [IO.FileInfo]::new($report).Length -gt 16MB) {
        throw 'DxDiag display report is unavailable.'
    }
    $settings = [Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [Xml.XmlReader]::Create($report,$settings)
    try {
        $xml = [Xml.XmlDocument]::new()
        $xml.XmlResolver = $null
        $xml.Load($reader)
    } finally { $reader.Dispose() }

    $result.adapters = @(foreach ($device in $xml.SelectNodes('/DxDiag/DisplayDevices/DisplayDevice')) {
        $name = $device.SelectSingleNode('CardName')
        if (!$name -or !$name.InnerText.Trim()) { continue }
        $model = $device.SelectSingleNode('DriverModel')
        $version = $device.SelectSingleNode('DriverVersion')
        $vendorId = $device.SelectSingleNode('VendorID')
        $deviceId = $device.SelectSingleNode('DeviceID')
        $attributes = $device.SelectSingleNode('HardwareSchedulingAttributes')
        $support = $null
        $enabled = $null
        if ($attributes) {
            $match = [regex]::Match($attributes.InnerText,'\bDriverSupportState:\s*([A-Za-z][A-Za-z0-9_]*)')
            if ($match.Success) { $support = $match.Groups[1].Value }
            $match = [regex]::Match($attributes.InnerText,'\bEnabled:\s*(True|False)\b',[Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($match.Success) { $enabled = [bool]::Parse($match.Groups[1].Value) }
        }
        [pscustomobject]@{name=$name.InnerText.Trim(); driverModel=$(if ($model) {$model.InnerText.Trim()});
            driverVersion=$(if ($version) {$version.InnerText.Trim()});
            device=$(if ($vendorId -and $deviceId) { "$($vendorId.InnerText)/$($deviceId.InnerText)" });
            driverSupport=$support; enabled=$enabled}
    })
    $result.adapters = @($result.adapters | Sort-Object name,device,driverModel,driverVersion,driverSupport,enabled -Unique)
    if ($result.adapters.Count) {
        $known = @($result.adapters | Where-Object { $null -ne $_.enabled })
        $result.status = if ($known.Count -eq $result.adapters.Count) {'Observed'} elseif ($known.Count) {'Partial'} else {'Unknown'}
    }
} catch [TimeoutException] { $result.status = 'TimedOut' }
catch { $result.status = Get-BarqFailureStatus $_ }
finally {
    if ($process) {
        try { if (!$process.HasExited) { $process.Kill(); $null = $process.WaitForExit(3000) } } catch {}
        $process.Dispose()
    }
    try {
        if ([IO.File]::Exists($report)) { [IO.File]::Delete($report) }
        if ([IO.Directory]::Exists($directory)) { [IO.Directory]::Delete($directory) }
    } catch {}
}
$result.tracking = Get-BarqHagsTracking $DataRoot $result
$result

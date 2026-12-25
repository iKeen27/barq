#requires -Version 5.1
# Read-only checks for setup mistakes that are easy to miss. Nothing here changes Windows, drivers or firmware.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function New-Check($Id,$Level,$Data=@{}) { [pscustomobject]@{id=$Id;level=$Level;data=$Data} }
# A failed read is reported as unknown. It never counts as healthy.
function Test-Item($Id,[scriptblock]$Read) {
    try { $found = & $Read; if ($found) { $found } } catch { New-Check $Id 'unknown' }
}
function Get-Cim($Class,$Filter,$Namespace='root/cimv2') {
    $query = @{ClassName=$Class;Namespace=$Namespace;OperationTimeoutSec=8}
    if ($Filter) { $query.Filter = $Filter }
    @(Get-CimInstance @query)
}
function Read-Reg($Path,$Name) {
    try { (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { $null }
}

# Decodes the rated speed from common gaming kit names. Unknown names return nothing instead of a guess.
function Get-RatedMemorySpeed([string]$Part,[int]$Generation) {
    $name = $Part.Trim().ToUpperInvariant()
    if ($name -match '^KF([45])(\d{2})[CS]') { return [int]$Matches[2] * 100 }
    $known = if ($Generation -eq 5) { 4800,5200,5600,6000,6200,6400,6600,6800,7000,7200,7600,7800,8000,8200,8400 }
        else { 2133,2400,2666,2933,3000,3200,3466,3600,3733,3800,4000,4133,4266,4400 }
    foreach ($match in [regex]::Matches($name,'(?<!\d)\d{4}(?!\d)')) { if ([int]$match.Value -in $known) { return [int]$match.Value } }
    if ($name -match '^CM[A-Z]+\d+GX[45]M\d[A-Z](\d{4})' -and [int]$Matches[1] -in $known) { return [int]$Matches[1] }
}
function Get-MemoryChecks($Modules,[bool]$Portable) {
    if (!$Modules.Count) { return New-Check 'memorySpeed' 'unknown' }
    $generation = switch ([int]$Modules[0].SMBIOSMemoryType) { 26 {4} 34 {5} default {0} }
    $running = [int]($Modules | Measure-Object ConfiguredClockSpeed -Minimum).Minimum
    $reported = [int]($Modules | Measure-Object Speed -Minimum).Minimum
    $rated = @($Modules | ForEach-Object { Get-RatedMemorySpeed $_.PartNumber $generation } | Where-Object { $_ })
    $target = if ($rated.Count -eq $Modules.Count) { [int]($rated | Measure-Object -Minimum).Minimum } else { 0 }
    $data = @{running=$running;rated=$(if ($target) {$target} else {$reported})}
    if (!$running) { New-Check 'memorySpeed' 'unknown' }
    elseif ($target -and $running + 100 -lt $target) { New-Check 'memorySpeed' 'problem' $data }
    elseif ($running + 100 -lt $reported) { New-Check 'memorySpeed' 'warn' $data }
    elseif (!$target -and !$Portable -and (($generation -eq 5 -and $running -le 4800) -or ($generation -eq 4 -and $running -le 2666))) {
        New-Check 'memorySpeed' 'info' $data
    } else { New-Check 'memorySpeed' 'ok' $data }

    # Soldered memory often reports one entry, so portable PCs only get an informational note.
    $channels = @($Modules | ForEach-Object {
        if (($_.BankLabel + ' ' + $_.DeviceLocator) -match '(?i)(?:channel\s*|dimm[ _]?|controller\d-channel)([A-H])') { $Matches[1].ToUpperInvariant() }
    })
    $count = @{modules=$Modules.Count}
    if ($Modules.Count -eq 1) { New-Check 'memoryChannel' $(if ($Portable) {'info'} else {'problem'}) $count }
    elseif ($channels.Count -eq $Modules.Count -and @($channels | Sort-Object -Unique).Count -eq 1) { New-Check 'memoryChannel' 'warn' $count }
    elseif ($channels.Count -eq $Modules.Count) { New-Check 'memoryChannel' 'ok' $count }
    else { New-Check 'memoryChannel' 'info' $count }
}
function Get-DisplayChecks($Displays,$Adapters,[bool]$Portable) {
    if (!$Displays.Count) { return New-Check 'refresh' 'unknown' }
    foreach ($display in $Displays) {
        $level = if ($display.Best -gt $display.Current + 1) { if ($Portable) {'warn'} else {'problem'} } else { 'ok' }
        New-Check 'refresh' $level @{current=$display.Current;best=$display.Best;width=$display.Width;height=$display.Height}
    }
    if ($Portable) { return }
    $dedicated = @($Adapters | Where-Object { $_.Name -match 'NVIDIA|Radeon (RX|Pro|VII)|Intel.*Arc' })
    if (!$dedicated.Count) { return }
    $wrong = @($Displays | Where-Object { $_.Adapter -match 'Intel|Radeon' -and $_.Adapter -notmatch 'Radeon (RX|Pro|VII)|Arc' })
    New-Check 'displayCable' $(if ($wrong.Count) {'problem'} else {'ok'}) @{gpu=$dedicated[0].Name}
}

function Read-Displays {
    if (!('BarqDisplays' -as [type])) {
        Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public class BarqDisplay { public string Adapter; public int Width, Height, Current, Best; }
public static class BarqDisplays {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Device { public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Text; public int Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Mode { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        public short SpecVersion, DriverVersion, Size, DriverExtra; public int Fields, X, Y, Orientation, FixedOutput;
        public short Color, Duplex, YResolution, TTOption, Collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FormName;
        public short LogPixels; public int Bits, Width, Height, Flags, Frequency, IcmMethod, IcmIntent, MediaType, DitherType, R1, R2, PanW, PanH; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string device, int index, ref Device data, int flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsExW(string device, int index, ref Mode mode, int flags);
    public static BarqDisplay[] Read() {
        var result = new List<BarqDisplay>();
        for (int i = 0; ; i++) {
            var device = new Device(); device.cb = Marshal.SizeOf(typeof(Device));
            if (!EnumDisplayDevicesW(null, i, ref device, 0)) break;
            if ((device.Flags & 1) == 0 || (device.Flags & 8) != 0) continue;
            var now = new Mode(); now.Size = (short)Marshal.SizeOf(typeof(Mode));
            if (!EnumDisplaySettingsExW(device.Name, -1, ref now, 0) || now.Frequency < 2) continue;
            int best = now.Frequency;
            for (int m = 0; ; m++) {
                var mode = new Mode(); mode.Size = now.Size;
                if (!EnumDisplaySettingsExW(device.Name, m, ref mode, 0)) break;
                // Same resolution and depth only. Bit 2 marks an interlaced mode.
                if (mode.Width == now.Width && mode.Height == now.Height && mode.Bits == now.Bits && (mode.Flags & 2) == 0)
                    best = Math.Max(best, mode.Frequency);
            }
            result.Add(new BarqDisplay { Adapter = device.Text, Width = now.Width, Height = now.Height, Current = now.Frequency, Best = best });
        }
        return result.ToArray();
    }
}
'@
    }
    [BarqDisplays]::Read()
}

$system = $null
try { $system = (Get-Cim Win32_ComputerSystem)[0] } catch { $system = [pscustomobject]@{PCSystemType=0;Model='';HypervisorPresent=$false} }
$portable = $system.PCSystemType -in 2,8,9
$virtual = $system.Model -match 'Virtual|VMware|KVM|QEMU'
$adapters = @(try { Get-Cim Win32_VideoController } catch { $null = $_ })
$processor = try { (Get-Cim Win32_Processor)[0] } catch { $null }

$checks = @(
    if (!$virtual) {
        Test-Item 'refresh' { Get-DisplayChecks @(Read-Displays) $adapters $portable }
        Test-Item 'memorySpeed' { Get-MemoryChecks @(Get-Cim Win32_PhysicalMemory) $portable }
    }
    Test-Item 'gpuDriver' {
        if (!$adapters.Count) { throw 'No adapter' }
        if ($adapters | Where-Object Name -Match 'Basic (Display|Render)') { return New-Check 'gpuDriver' 'problem' @{missing=$true} }
        $oldest = $adapters | Where-Object { $_.DriverDate -and $_.Name -match 'NVIDIA|AMD|Radeon|Intel' } | Sort-Object DriverDate | Select-Object -Last 1
        if (!$oldest) { return }
        $months = [int](([DateTime]::Now - $oldest.DriverDate).TotalDays / 30.4)
        New-Check 'gpuDriver' $(if ($months -gt 12) {'warn'} else {'ok'}) @{gpu=$oldest.Name;months=$months}
    }
    Test-Item 'devices' {
        $broken = @(Get-Cim Win32_PnPEntity 'ConfigManagerErrorCode<>0 AND ConfigManagerErrorCode<>22 AND ConfigManagerErrorCode<>45')
        New-Check 'devices' $(if ($broken.Count) {'problem'} else {'ok'}) @{count=$broken.Count;names=@($broken | Select-Object -First 4 | ForEach-Object {
            # Unknown hardware has no name. Its first two ID parts name the model without a serial number.
            if ($_.Name) { [string]$_.Name } else { ($_.PNPDeviceID.Split('\') | Select-Object -First 2) -join '\' }
        })}
    }
    Test-Item 'systemDisk' {
        $letter = $env:SystemDrive[0]
        $number = (Get-Partition -DriveLetter $letter -ErrorAction Stop).DiskNumber
        $disk = Get-PhysicalDisk -ErrorAction Stop | Where-Object DeviceId -EQ $number | Select-Object -First 1
        if (!$disk) { throw 'Disk not mapped' }
        $level = if ($disk.HealthStatus -ne 'Healthy' -or $disk.MediaType -eq 'HDD') {'problem'} elseif ($disk.MediaType -eq 'Unspecified') {'info'} else {'ok'}
        New-Check 'systemDisk' $level @{type=[string]$disk.MediaType;health=[string]$disk.HealthStatus}
    }
    Test-Item 'diskSpace' {
        $drive = [IO.DriveInfo]::new($env:SystemDrive)
        $free = [Math]::Round($drive.AvailableFreeSpace / 1GB)
        $percent = [Math]::Round(100 * $drive.AvailableFreeSpace / $drive.TotalSize)
        New-Check 'diskSpace' $(if ($free -lt 5) {'problem'} elseif ($percent -lt 10 -or $free -lt 15) {'warn'} else {'ok'}) @{free=$free;percent=$percent}
    }
    Test-Item 'crashes' {
        $since = [DateTime]::Now.AddDays(-30)
        $count = { param($Provider,$Ids)
            $filter = @{LogName='System';ProviderName=$Provider;StartTime=$since}
            if ($Ids) { $filter.Id = $Ids }
            try { @(Get-WinEvent -FilterHashtable $filter -MaxEvents 200 -ErrorAction Stop | Where-Object Level -In 1,2,3).Count }
            catch { if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound|ProviderNotFound|LogsAndProvidersDontOverlap') { 0 } else { throw } }
        }
        # Unplugged USB drives log the same events, so only disks inside this PC count.
        $inside = @(Get-Disk -ErrorAction Stop | Where-Object BusType -NotIn 'USB','SD','MMC' | ForEach-Object { 'Harddisk' + $_.Number + '\' })
        $diskErrors = try { @(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='disk';Id=7,51,153;StartTime=$since} -MaxEvents 200 -ErrorAction Stop |
            Where-Object { $path = [string]$_.Properties[0].Value; @($inside | Where-Object { $path.Contains($_) }).Count }).Count
        } catch { if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') { 0 } else { throw } }
        $data = @{hardware=(& $count 'Microsoft-Windows-WHEA-Logger'); power=(& $count 'Microsoft-Windows-Kernel-Power' 41)
            display=(& $count 'Display' 4101); disk=$diskErrors}
        $level = if ($data.hardware -ge 3 -or $data.disk -ge 3 -or $data.power -ge 5) {'problem'} elseif ($data.hardware -or $data.disk -or $data.display -or $data.power -ge 2) {'warn'} else {'ok'}
        New-Check 'crashes' $level $data
    }
    Test-Item 'power' {
        $text = (& "$env:SystemRoot\System32\powercfg.exe" /query SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX) -join "`n"
        $values = [regex]::Matches($text,'0x([0-9a-fA-F]{8})\s*(?:\n|$)')
        if ($LASTEXITCODE -or $values.Count -lt 2) { throw 'Unreadable plan' }
        # The last two values are plugged in and battery, in that order.
        $limit = [Convert]::ToInt32($values[$values.Count-2].Groups[1].Value,16)
        $saver = $text -match 'a1841308-3541-4fab-bc81-f71556f20b4a'
        New-Check 'power' $(if ($limit -lt 100 -or $saver) {'warn'} else {'ok'}) @{limit=$limit;saver=$saver}
    }
    Test-Item 'ethernet' {
        $wired = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' -and $_.MediaType -eq '802.3' })
        if (!$wired.Count) { return }
        $slowest = [Math]::Round(($wired | Measure-Object ReceiveLinkSpeed -Minimum).Minimum / 1e6)
        New-Check 'ethernet' $(if ($slowest -le 100) {'warn'} else {'ok'}) @{mbps=$slowest}
    }
    Test-Item 'rebar' {
        $tool = "$env:SystemRoot\System32\nvidia-smi.exe"
        if (![IO.File]::Exists($tool)) { return }
        $text = (& $tool -q -d MEMORY) -join "`n"
        if ($LASTEXITCODE -or $text -notmatch 'BAR1 Memory Usage\s+Total\s+:\s+(\d+) MiB') { throw 'BAR size not reported' }
        New-Check 'rebar' $(if ([int]$Matches[1] -le 256) {'warn'} else {'ok'}) @{size=[int]$Matches[1]}
    }
    Test-Item 'microcode' {
        $key = 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0'
        # Raptor Lake desktop die only. Other 13th and 14th generation parts use a separate revision series.
        if ((Read-Reg $key Identifier) -notmatch 'Family 6 Model 183 ' -or $processor.Name -notmatch 'i[579]-1[34]\d{3}(K|KF|KS|F|T)?(\s|$)') { return }
        $revision = [BitConverter]::ToUInt32([byte[]](Read-Reg $key 'Update Revision'),4)
        New-Check 'microcode' $(if ($revision -lt 0x12F) {'problem'} else {'ok'}) @{revision=('0x{0:X}' -f $revision)}
    }
    Test-Item 'secureBoot' {
        $state = Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' UEFISecureBootEnabled
        if ($null -eq $state) { throw 'Not reported' }
        New-Check 'secureBoot' $(if ($state -eq 1) {'ok'} else {'warn'})
    }
    Test-Item 'tpm' {
        $chip = @(Get-Cim Win32_PnPEntity "PNPDeviceID LIKE 'ACPI\\MSFT0101%'")
        New-Check 'tpm' $(if ($chip.Count) {'ok'} else {'warn'})
    }
    Test-Item 'bootOptions' {
        $options = [string](Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control' SystemStartOptions)
        $left = @(foreach ($word in 'TESTSIGNING','NUMPROC','TRUNCATEMEMORY','REMOVEMEMORY') { if ($options -match $word) { $word } })
        New-Check 'bootOptions' $(if ($left.Count) {'warn'} else {'ok'}) @{names=$left}
    }
    Test-Item 'antivirus' {
        $names = @(Get-Cim AntiVirusProduct $null 'root/SecurityCenter2' | ForEach-Object displayName | Sort-Object -Unique)
        $extra = @($names | Where-Object { $_ -notmatch 'Windows Defender|Microsoft Defender' })
        New-Check 'antivirus' $(if (!$names.Count -or $extra.Count -gt 1) {'warn'} else {'ok'}) @{names=$names}
    }
    Test-Item 'restart' {
        $pending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
            (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
        $days = [int]([Math]::Floor(([DateTime]::Now - (Get-Cim Win32_OperatingSystem)[0].LastBootUpTime).TotalDays))
        New-Check 'restart' $(if ($pending -or $days -ge 10) {'warn'} else {'ok'}) @{pending=$pending;days=$days}
    }
    Test-Item 'activation' {
        $license = @(Get-Cim SoftwareLicensingProduct "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL")
        if (!$license.Count) { return New-Check 'activation' 'warn' }
        New-Check 'activation' $(if ($license | Where-Object LicenseStatus -EQ 1) {'ok'} else {'warn'})
    }
)
$guard = try { (Get-Cim Win32_DeviceGuard $null 'root/Microsoft/Windows/DeviceGuard')[0] } catch { $null }
$bios = try { (Get-Cim Win32_BIOS)[0] } catch { $null }
$board = try { (Get-Cim Win32_BaseBoard)[0] } catch { $null }
$facts = @{
    board=$(if ($board) { ('{0} {1}' -f $board.Manufacturer,$board.Product).Trim() })
    vendor=$(switch -Regex ($board.Manufacturer) { 'ASUS' {'asus'} 'Micro-Star|MSI' {'msi'} 'Gigabyte' {'gigabyte'} 'ASRock' {'asrock'} })
    biosVersion=$bios.SMBIOSBIOSVersion
    biosDate=$(if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') })
    cpu=$(if ($processor) { $processor.Name.Trim() })
    smt=$(if ($processor) { $processor.NumberOfLogicalProcessors -gt $processor.NumberOfCores })
    portable=$portable
    virtualization=$(if ($processor) { [bool]($processor.VirtualizationFirmwareEnabled -or $system.HypervisorPresent) })
    # Property 3 means DMA protection is available, which needs the IOMMU.
    iommu=$(if ($guard) { 3 -in @($guard.AvailableSecurityProperties) })
    integrity=$(if ($guard) { 2 -in @($guard.SecurityServicesRunning) })
}
ConvertTo-Json -InputObject @{checks=$checks;facts=$facts} -Depth 5 -Compress

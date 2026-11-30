#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ConsoleUser)

$ErrorActionPreference = 'Stop'
$name = 'Barq-Windows11Pro-Lab'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$base = Join-Path $root 'Barq-Windows11Pro-Lab.vhdx'
$installed = Join-Path $root 'Barq-Windows11Pro-Installed.vhdx'
$iso = Join-Path $root 'Windows11-26H2-x64-en-US.iso'
$evidence = Join-Path $root 'installer-ready.json'
$state = [ordered]@{name=$name; status='Started'; error=$null}
$attached = $false
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { if ($identity.Name -ine $ConsoleUser) { throw 'Approve with the current Windows account.' } }
    finally { $identity.Dispose() }
    $vm = Get-VM -Name $name
    $drive = @(Get-VMHardDiskDrive -VMName $name)
    $dvd = @(Get-VMDvdDrive -VMName $name)
    if ($vm.Generation -ne 2 -or $drive.Count -ne 1 -or $drive[0].Path -ine $installed -or
        $dvd.Count -ne 1 -or $dvd[0].Path -ine $iso -or
        (Get-VHD -Path $base).Size -ne 64GB -or (Get-Item -LiteralPath $base).Length -ne 4MB) {
        throw 'The disposable VM, preserved image or original blank VHD could not be verified.'
    }
    if ($vm.State -eq 'Running') { Stop-VM -Name $name -TurnOff -Confirm:$false }
    if ((Get-VM -Name $name).State -ne 'Off') { throw 'The test VM did not stop.' }
    try {
        $mount = Mount-VHD -Path $installed -ReadOnly -NoDriveLetter -Passthru
        $attached = $true
        $knownDisk = Get-VHD -Path $installed
        $hostDisk = (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber
        if ($knownDisk.DiskNumber -eq $hostDisk -or $knownDisk.DiskNumber -ne $mount.DiskNumber) {
            throw 'The diagnostic disk could not be distinguished from the host.'
        }
        $part = @(Get-Partition -DiskNumber $mount.DiskNumber | Where-Object GptType -EQ '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}')
        if ($part.Count -ne 1) { throw 'Expected one guest Windows partition.' }
        $letter = $part[0].DriveLetter
        if (!$letter -or $letter -eq [char]0) {
            $used = @((Get-Volume).DriveLetter) + @((Get-PSDrive -PSProvider FileSystem).Name)
            $letter = @('R','S','T','U','V','W') | Where-Object {$_ -notin $used} | Select-Object -First 1
            if (!$letter) { throw 'No drive letter available for the guest log.' }
            Add-PartitionAccessPath -DiskNumber $mount.DiskNumber -PartitionNumber $part[0].PartitionNumber -AccessPath "${letter}:"
        }
        if ((Get-Partition -DriveLetter $letter).DiskNumber -ne $mount.DiskNumber) { throw 'Unexpected guest log volume.' }
        $guestLog = "${letter}:\Windows\Panther\setuperr.log"
        if (Test-Path -LiteralPath $guestLog -PathType Leaf) {
            $destination = Join-Path $root ('guest-setuperr-' + [guid]::NewGuid().ToString('N') + '.log')
            Copy-Item -LiteralPath $guestLog -Destination $destination
            $state.guestLog = $destination
        }
    } catch { $state.guestLogError = $_.Exception.Message }
    finally { if ($attached) { Dismount-VHD -Path $installed; $attached = $false } }
    Set-VMHardDiskDrive -VMHardDiskDrive $drive[0] -Path $base
    Set-VMFirmware -VMName $name -FirstBootDevice (Get-VMDvdDrive -VMName $name)
    if (@(Get-VMConnectAccess -VMName $name -UserName $ConsoleUser).Count -eq 0) {
        Grant-VMConnectAccess -VMName $name -UserName $ConsoleUser
    }
    if ((Get-VMHardDiskDrive -VMName $name).Path -ine $base -or
        @(Get-VMConnectAccess -VMName $name -UserName $ConsoleUser).Count -ne 1) { throw 'Installer preparation could not be verified.' }
    $state.status = 'ReadyForInstaller'
} catch {
    $state.status = 'Failed'
    $state.error = $_.Exception.Message
} finally {
    $state | ConvertTo-Json | Set-Content -LiteralPath $evidence -Encoding UTF8
}
if ($state.status -ne 'ReadyForInstaller') { exit 1 }

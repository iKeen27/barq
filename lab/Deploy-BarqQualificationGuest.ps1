#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$name = 'Barq-Windows11Pro-Lab'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$iso = Join-Path $root 'Windows11-26H2-x64-en-US.iso'
$disk = Join-Path $root 'Barq-Windows11Pro-Lab.vhdx'
$resultPath = Join-Path $root 'deployment.json'
$result = [ordered]@{name=$name; status='Started'; error=$null}
$isoMountedHere = $false
$vhdMountedHere = $false
$activeDisk = $null
function Assert-LabPartition($Partition,[int]$Number) {
    if ($Partition.DiskNumber -ne $Number) { throw 'Guest partition identity changed.' }
}
function Get-LabBootDisk {
    $drives = @(Get-VMHardDiskDrive -VMName $name)
    if ($drives.Count -ne 1) { throw 'Expected exactly one lab disk.' }
    $path = [IO.Path]::GetFullPath($drives[0].Path)
    $vhd = Get-VHD -Path $path
    if ($vhd.Size -ne 64GB -or (Get-Item -LiteralPath $path).Length -ne 4MB) {
        throw 'The lab virtual disk is no longer blank.'
    }
    if ($path -ine $disk) {
        if ([IO.Path]::GetDirectoryName($path) -ine $root -or
            [IO.Path]::GetFileName($path) -notmatch '^Barq-Windows11Pro-Lab_[0-9a-f-]{36}\.avhdx$' -or
            $vhd.VhdType -ne 'Differencing' -or !$vhd.ParentPath -or
            [IO.Path]::GetFullPath($vhd.ParentPath) -ine $disk -or (Get-Item -LiteralPath $disk).Length -ne 4MB) {
            throw 'The active disk does not match the lab virtual disk or its automatic checkpoint.'
        }
    }
    return $path
}
try {
    $vm = Get-VM -Name $name
    $setup = Get-Content -Raw -LiteralPath (Join-Path $root 'provisioning.json') | ConvertFrom-Json
    if ($setup.status -ne 'Verified' -or $vm.Generation -ne 2) { throw 'The VM does not match the provisioned lab.' }
    $activeDisk = Get-LabBootDisk
    $knownMedia = Get-Content -Raw -LiteralPath (Join-Path $root 'media.json') | ConvertFrom-Json
    if ($knownMedia.sha256 -cne 'BD4307DF32BC8AF33B39CCECB1174AEB345386630F89A2B86C7A4E36B55EA650' -or
        (Get-Item -LiteralPath $iso).Length -ne 9047330816L) { throw 'Verified installation media is unavailable.' }
    if ((Get-FileHash -LiteralPath $iso).Hash -cne $knownMedia.sha256) { throw 'The installation media changed.' }
    $existing = Get-DiskImage -ImagePath $iso
    if (!$existing.Attached) {
        $null = Mount-DiskImage -ImagePath $iso -StorageType ISO -Access ReadOnly -PassThru
        $isoMountedHere = $true
    }
    $volume = Get-DiskImage -ImagePath $iso | Get-Volume
    if (!$volume.DriveLetter) { throw 'The ISO has no assigned drive letter.' }
    $media = "$($volume.DriveLetter):\sources"
    $wim = @(foreach ($file in 'install.wim','install.esd') {
        $candidate = Join-Path $media $file
        if ([IO.File]::Exists($candidate)) { $candidate }
    })
    if ($wim.Count -ne 1) { throw 'Expected a single Windows installation image.' }
    $pro = @(Get-WindowsImage -ImagePath $wim[0] | Where-Object ImageName -CEQ 'Windows 11 Pro')
    if ($pro.Count -ne 1) { throw 'The ISO must contain exactly one Windows 11 Pro image.' }
    $result.imageIndex=$pro[0].ImageIndex
    $result.imageName=$pro[0].ImageName
    $activeDisk = Get-LabBootDisk
    Set-VM -Name $name -AutomaticCheckpointsEnabled $false
    if ($vm.State -eq 'Running') { Stop-VM -Name $name -TurnOff -Confirm:$false }
    $activeDisk = Get-LabBootDisk
    if ((Get-VM -Name $name).State -ne 'Off' -or (Get-VHD -Path $activeDisk).Attached) {
        throw 'The lab VHD is in use.'
    }
    $attachment = Mount-VHD -Path $activeDisk -NoDriveLetter -Passthru
    $vhdMountedHere = $true
    $target = Get-Disk -Number $attachment.DiskNumber
    if ($target.IsBoot -or $target.IsSystem -or $target.Size -ne 64GB -or
        $target.PartitionStyle -ne 'RAW' -or @(Get-Partition -DiskNumber $target.Number -ErrorAction SilentlyContinue).Count) {
        throw 'The attached lab disk is not blank or its identity could not be verified.'
    }
    $number = [int]$target.Number
    Initialize-Disk -Number $number -PartitionStyle GPT
    $efi = New-Partition -DiskNumber $number -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
    $null = New-Partition -DiskNumber $number -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}'
    $windows = New-Partition -DiskNumber $number -UseMaximumSize -AssignDriveLetter
    Assert-LabPartition $efi $number
    Assert-LabPartition $windows $number
    $mountedLetters = @((Get-Volume).DriveLetter)
    $efiLetter = @('S','T','U','V','X','Y','Z') | Where-Object { $_ -notin $mountedLetters } | Select-Object -First 1
    if (!$efiLetter -or !$windows.DriveLetter) { throw 'Guest partition drive letters are unavailable.' }
    Add-PartitionAccessPath -DiskNumber $number -PartitionNumber $efi.PartitionNumber -AccessPath "${efiLetter}:\"
    $efiPartition = Get-Partition -DriveLetter $efiLetter
    $winPartition = Get-Partition -DriveLetter $windows.DriveLetter
    Assert-LabPartition $efiPartition $number
    Assert-LabPartition $winPartition $number
    $null = Format-Volume -Partition $efiPartition -FileSystem FAT32 -NewFileSystemLabel 'BARQ EFI' -Confirm:$false
    $null = Format-Volume -Partition $winPartition -FileSystem NTFS -NewFileSystemLabel 'BARQ PRO' -Confirm:$false
    $windowsRoot = "$($windows.DriveLetter):\"
    $efiRoot = "${efiLetter}:\"
    $log = Join-Path $root 'deployment-dism.log'
    $dism = Join-Path ([Environment]::SystemDirectory) 'dism.exe'
    & $dism /Apply-Image "/ImageFile:$($wim[0])" "/Index:$($result.imageIndex)" "/ApplyDir:$windowsRoot" /CheckIntegrity "/LogPath:$log" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "DISM apply failed with exit code $LASTEXITCODE." }
    $bcd = Join-Path ([Environment]::SystemDirectory) 'bcdboot.exe'
    $windowsFolder = Join-Path $windowsRoot 'Windows'
    & $bcd $windowsFolder /s "${efiLetter}:" /f UEFI | Out-Null
    if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists((Join-Path $efiRoot 'EFI\Microsoft\Boot\BCD'))) {
        throw 'Guest EFI Windows boot files could not be verified.'
    }
    $kit = Get-ChildItem -LiteralPath $root -Filter 'GuestKit-*.zip' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (!$kit) { throw 'Qualification kit is unavailable.' }
    Expand-Archive -LiteralPath $kit.FullName -DestinationPath (Join-Path $windowsRoot 'BarqQualification')
    Dismount-VHD -Path $activeDisk
    $vhdMountedHere = $false
    Set-VMFirmware -VMName $name -FirstBootDevice (Get-VMHardDiskDrive -VMName $name)
    $null = Start-VM -Name $name
    $result.vmState = [string](Get-VM -Name $name).State
    if ($result.vmState -ne 'Running') { throw 'Deployed guest did not start.' }
    $result.status='DeployedAndStarted'
} catch {
    $result.status='Failed'
    $result.error=$_.Exception.Message
} finally {
    try {
        if ($vhdMountedHere) { Dismount-VHD -Path $activeDisk -ErrorAction Stop }
        if ($isoMountedHere) { Dismount-DiskImage -ImagePath $iso -ErrorAction Stop }
    } catch {
        $result.status='Failed'
        $result.error=$_.Exception.Message
    }
    $result | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
}
if ($result.status -ne 'DeployedAndStarted') { exit 1 }

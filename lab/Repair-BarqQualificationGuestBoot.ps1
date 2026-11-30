#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$RepairGuestDeviceReferences)

$ErrorActionPreference = 'Stop'
$name = 'Barq-Windows11Pro-Lab'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$base = Join-Path $root 'Barq-Windows11Pro-Lab.vhdx'
$standalone = Join-Path $root 'Barq-Windows11Pro-Installed.vhdx'
$resultPath = Join-Path $root 'boot-recovery.json'
$result = [ordered]@{name=$name; status='Started'; error=$null}
$mounted = $false
$diskPath = $null
function Get-LabVolumeRoot($Partition,[int]$DiskNumber) {
    if ($Partition.DiskNumber -ne $DiskNumber) { throw 'Partition is outside the mounted lab VHD.' }
    $letter = $Partition.DriveLetter
    if (!$letter -or $letter -eq [char]0) {
        $used = @((Get-Volume).DriveLetter) + @((Get-PSDrive -PSProvider FileSystem).Name)
        $letter = @('R','S','T','U','V','W','X','Y','Z') | Where-Object { $_ -notin $used } | Select-Object -First 1
        if (!$letter) { throw 'No free drive letter for the lab partition.' }
        Add-PartitionAccessPath -DiskNumber $DiskNumber -PartitionNumber $Partition.PartitionNumber -AccessPath "${letter}:"
    }
    $check = Get-Partition -DriveLetter $letter
    if ($check.DiskNumber -ne $DiskNumber -or $check.PartitionNumber -ne $Partition.PartitionNumber) {
        throw 'Drive letter did not map to the expected guest partition.'
    }
    return "${letter}:\"
}

function New-LabBcdStore([string]$EfiRoot,[string]$OsRoot) {
    $bootFolder = Join-Path $EfiRoot 'EFI\Microsoft\Boot'
    $bootManager = Join-Path $bootFolder 'bootmgfw.efi'
    if (![IO.File]::Exists($bootManager) -or ![IO.File]::Exists((Join-Path $EfiRoot 'EFI\Boot\bootx64.efi')) -or
        ![IO.File]::Exists((Join-Path $OsRoot 'Windows\System32\winload.efi'))) { throw 'Guest EFI binaries are missing.' }
    $edit = Join-Path ([Environment]::SystemDirectory) 'bcdedit.exe'
    $suffix = [guid]::NewGuid().ToString('N')
    $stage = Join-Path $bootFolder "BCD-build-$suffix"
    $target = Join-Path $bootFolder 'BCD'
    $id = [guid]::NewGuid().ToString('B')
    function Invoke-GuestBcd([string[]]$Arguments) {
        # Every edit explicitly targets the new store on the verified VHD's EFI volume.
        if ($Arguments.Count -lt 2 -or $Arguments[1] -cne $stage -or $Arguments[0] -notin '/createstore','/store') {
            throw 'Invalid guest BCD target.'
        }
        $lines = & $edit @Arguments
        if ($LASTEXITCODE -ne 0) { throw ('Guest BCDEdit failed: ' + ($lines -join ' ')) }
        $lines
    }
    Invoke-GuestBcd @('/createstore',$stage) | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/create','{bootmgr}','/d','Windows Boot Manager') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set','{bootmgr}','device','boot') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set','{bootmgr}','path','\EFI\Microsoft\Boot\bootmgfw.efi') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/create',$id,'/d','Windows 11 Pro','/application','osloader') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set',$id,'device','locate') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set',$id,'osdevice','locate') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set',$id,'path','\Windows\System32\winload.efi') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/set',$id,'systemroot','\Windows') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/displayorder',$id,'/addfirst') | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/default',$id) | Out-Null
    Invoke-GuestBcd @('/store',$stage,'/timeout','0') | Out-Null
    $evidence = Invoke-GuestBcd @('/store',$stage,'/enum','all','/v') | Out-String
    if ($evidence -notmatch [regex]::Escape($id) -or !$evidence.Contains('\Windows\System32\winload.efi') -or
        $evidence -match '(?i)\bvhd=' -or $evidence -notmatch '(?im)^osdevice\s+locate') {
        throw 'The new offline guest BCD failed verification.'
    }
    [IO.File]::WriteAllText((Join-Path $root 'guest-bcd.txt'),$evidence)
    foreach ($name in 'BCD','BCD.LOG','BCD.LOG1','BCD.LOG2') {
        $old = Join-Path $bootFolder $name
        if ([IO.File]::Exists($old)) { [IO.File]::Move($old,$old + '.before-' + $suffix) }
    }
    [IO.File]::Move($stage,$target)
    if (![IO.File]::Exists($target)) { throw 'The offline guest BCD did not activate.' }
}

try {
    $previous = Get-Content -LiteralPath (Join-Path $root 'deployment.json') -Raw | ConvertFrom-Json
    if ($previous.imageName -cne 'Windows 11 Pro' -or $previous.error -cne 'Guest EFI Windows boot files could not be verified.') {
        throw 'Expected a completed Pro image with an EFI setup failure.'
    }
    $vm = Get-VM -Name $name
    $drives = @(Get-VMHardDiskDrive -VMName $name)
    if ($vm.Generation -ne 2 -or $drives.Count -ne 1) { throw 'Unexpected lab VM state.' }
    if ($RepairGuestDeviceReferences) {
        if ($drives[0].Path -ine $standalone -or $vm.State -notin 'Off','Running') {
            throw 'Expected the prepared standalone guest disk.'
        }
        $observedStore = Get-Content -LiteralPath (Join-Path $root 'guest-bcd.txt') -Raw
        if ($observedStore -notmatch '(?i)\bvhd=') { throw 'The captured guest store does not have the host-reference error.' }
        if ($vm.State -eq 'Running') { Stop-VM -Name $name -TurnOff -Confirm:$false }
    }
    if ((Get-VM -Name $name).State -ne 'Off') { throw 'The lab VM must be off.' }
    $registered = [IO.Path]::GetFullPath($drives[0].Path)
    if ($registered -ieq $base) {
        $prepared = @(foreach ($file in (Get-ChildItem -LiteralPath $root -File -Filter 'Barq-Windows11Pro-Lab_*.avhdx')) {
            if ($file.Length -le 1GB -or $file.Name -notmatch '^Barq-Windows11Pro-Lab_[0-9a-f-]{36}\.avhdx$') { continue }
            $candidate = Get-VHD -Path $file.FullName
            if (!$candidate.Attached -and $candidate.VhdType -eq 'Differencing' -and $candidate.Size -eq 64GB -and
                $candidate.ParentPath -and [IO.Path]::GetFullPath($candidate.ParentPath) -ieq $base) { $file.FullName }
        })
        if ($prepared.Count -ne 1) { throw 'A unique populated checkpoint of the lab disk was not found.' }
        $result.preparedCheckpoint = [IO.Path]::GetFileName($prepared[0])
        if (![IO.File]::Exists($standalone)) {
            Convert-VHD -Path $prepared[0] -DestinationPath $standalone -VHDType Dynamic
        }
        $diskPath = $standalone
    } else {
        $diskPath = $registered
    }
    $vhd = Get-VHD -Path $diskPath
    if ($vhd.Size -ne 64GB -or $vhd.Attached -or
        ($diskPath -in $base,$standalone -and $vhd.VhdType -ne 'Dynamic') -or
        ($diskPath -notin $base,$standalone -and ([IO.Path]::GetDirectoryName($diskPath) -ine $root -or
            [IO.Path]::GetFileName($diskPath) -notmatch '^Barq-Windows11Pro-Lab_[0-9a-f-]{36}\.avhdx$' -or
            !$vhd.ParentPath -or [IO.Path]::GetFullPath($vhd.ParentPath) -ine $base))) {
        throw 'The VHD is not the isolated lab disk.'
    }
    $attachment = Mount-VHD -Path $diskPath -NoDriveLetter -Passthru
    $mounted = $true
    $hostDisk = (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber
    $attached = Get-VHD -Path $diskPath
    if (!$attached.Attached -or $null -eq $attached.DiskNumber -or $attached.DiskNumber -eq $hostDisk -or
        $attached.DiskNumber -ne $attachment.DiskNumber) {
        throw 'The attached VHD cannot be distinguished from the host boot disk.'
    }
    $disk = Get-Disk -Number $attached.DiskNumber
    $result.diskFile = [IO.Path]::GetFileName($diskPath)
    $result.diskNumber = $disk.Number
    $result.diskBytes = $disk.Size
    $result.diskStyle = [string]$disk.PartitionStyle
    $result.diskWasOffline = [bool]$disk.IsOffline
    $result.diskIsSystem = [bool]$disk.IsSystem
    if ($disk.Size -ne 64GB -or $disk.IsBoot) { throw 'Unexpected mounted VHD size or host boot flag.' }
    if ($disk.IsOffline) {
        Set-Disk -Number $disk.Number -IsOffline $false
    }
    Update-HostStorageCache
    $disk = Get-Disk -Number $attached.DiskNumber
    $result.diskStyle = [string]$disk.PartitionStyle
    if ($disk.PartitionStyle -ne 'GPT') { throw 'The mounted lab VHD does not contain the expected GPT partitions.' }
    $parts = @(Get-Partition -DiskNumber $disk.Number)
    $efi = @($parts | Where-Object GptType -EQ '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}')
    $windows = @($parts | Where-Object GptType -EQ '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}')
    if ($efi.Count -ne 1 -or $windows.Count -ne 1) { throw 'Expected one EFI and one Windows partition.' }
    $result.step = 'MountEfiPartition'
    $efiRoot = Get-LabVolumeRoot $efi[0] $disk.Number
    $result.efiRoot = $efiRoot
    $result.step = 'MountWindowsPartition'
    $windowsRoot = Get-LabVolumeRoot $windows[0] $disk.Number
    $result.windowsRoot = $windowsRoot
    $windowsFolder = Join-Path $windowsRoot 'Windows'
    $result.step = 'VerifyFilesystems'
    if (!(Test-Path -LiteralPath (Join-Path $windowsFolder 'System32\config\BCD-Template') -PathType Leaf) -or
        (Get-Volume -DriveLetter $efiRoot[0]).FileSystem -ne 'FAT32' -or
        (Get-Volume -DriveLetter $windowsRoot[0]).FileSystem -ne 'NTFS') {
        throw 'The expected Windows files or partition formats are unavailable.'
    }
    $result.step = 'ReadOfflineEdition'
    try { $edition = (Get-WindowsEdition -Path $windowsRoot).Edition }
    catch { $edition = $null; $result.editionReadError = $_.Exception.Message }
    if ($edition -and $edition -ne 'Professional') { throw 'The offline guest edition is not Professional.' }
    $result.edition = $edition
    $result.step = 'WriteGuestBootFiles'
    $store = Join-Path $efiRoot 'EFI\Microsoft\Boot\BCD'
    $output = [Collections.Generic.List[string]]::new()
    $verified = $false
    $bootTools = if (!$RepairGuestDeviceReferences) {
        (Join-Path $windowsFolder 'System32\bcdboot.exe'),(Join-Path ([Environment]::SystemDirectory) 'bcdboot.exe')
    }
    foreach ($bcd in $bootTools) {
        try {
            $stageLog = Join-Path $root ('bcdboot-' + [guid]::NewGuid().ToString('N'))
            $launch = Start-Process -FilePath $bcd -ArgumentList @($windowsFolder,'/s',$efiRoot.TrimEnd('\'),'/f','UEFI','/v') `
                -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput ($stageLog + '.out') -RedirectStandardError ($stageLog + '.err')
            $exit = $launch.ExitCode
            $result.bcdbootExitCode = $exit
            $output.Add("BCDBoot from $($bcd.Substring(0,2)) exit code $exit")
            foreach ($line in (Get-Content -LiteralPath ($stageLog + '.out'),($stageLog + '.err'))) { $output.Add([string]$line) }
            if ($exit -eq 0 -and [IO.File]::Exists($store)) { $verified = $true; break }
        } catch { $output.Add($_.Exception.Message) }
    }
    if ($output.Count) { $output | Out-File -LiteralPath (Join-Path $root 'boot-recovery-bcdboot.log') -Encoding UTF8 }
    if (!$verified) {
        $result.step = 'BuildIndependentGuestBcd'
        New-LabBcdStore $efiRoot $windowsRoot
        $result.bootStoreMethod = 'ExplicitOfflineStore'
    } else {
        $result.bootStoreMethod = 'BCDBoot'
    }
    $kit = Get-ChildItem -LiteralPath $root -Filter 'GuestKit-*.zip' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (!$kit) { throw 'Qualification kit is unavailable.' }
    $qualification = Join-Path $windowsRoot 'BarqQualification'
    if (![IO.File]::Exists((Join-Path $qualification 'Invoke-EverythingStartupLab.ps1'))) {
        Expand-Archive -LiteralPath $kit.FullName -DestinationPath $qualification
    }
    Dismount-VHD -Path $diskPath
    $mounted = $false
    if ($diskPath -ine $registered) {
        $current = @(Get-VMHardDiskDrive -VMName $name)
        if ($current.Count -ne 1 -or $current[0].Path -ine $registered) { throw 'The registered VM disk changed.' }
        Set-VMHardDiskDrive -VMHardDiskDrive $current[0] -Path $diskPath
    }
    if ((Get-VMHardDiskDrive -VMName $name).Path -ine $diskPath) { throw 'The prepared guest disk did not attach.' }
    Set-VMFirmware -VMName $name -FirstBootDevice (Get-VMHardDiskDrive -VMName $name)
    $null = Start-VM -Name $name
    $result.vmState = [string](Get-VM -Name $name).State
    if ($result.vmState -ne 'Running') { throw 'The repaired guest did not start.' }
    $result.status='RepairedAndStarted'
} catch {
    $result.status='Failed'
    $result.error=$_.Exception.Message
    $result.location=$_.ScriptStackTrace
} finally {
    if ($mounted) {
        try { Dismount-VHD -Path $diskPath -ErrorAction Stop }
        catch { $result.status='Failed'; $result.dismountError=$_.Exception.Message }
    }
    $result | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
}
if ($result.status -ne 'RepairedAndStarted') { exit 1 }

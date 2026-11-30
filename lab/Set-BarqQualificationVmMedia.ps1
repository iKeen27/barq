#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$StartSetup)

$ErrorActionPreference = 'Stop'
$name = 'Barq-Windows11Pro-Lab'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$iso = Join-Path $root 'Windows11-26H2-x64-en-US.iso'
$disk = Join-Path $root 'Barq-Windows11Pro-Lab.vhdx'
$out = Join-Path $root 'media.json'
$result = [ordered]@{name=$name; status='Started'; error=$null}
try {
    $vm = Get-VM -Name $name
    $disks = @(Get-VMHardDiskDrive -VMName $name)
    if ($vm.State -ne 'Off' -or $disks.Count -ne 1 -or $disks[0].Path -ine $disk) {
        throw 'Unexpected VM state or disk identity.'
    }
    $hash = (Get-FileHash -LiteralPath $iso -Algorithm SHA256).Hash
    if ($hash -cne 'BD4307DF32BC8AF33B39CCECB1174AEB345386630F89A2B86C7A4E36B55EA650') {
        throw 'Windows installation media digest mismatch.'
    }
    $dvd = @(Get-VMDvdDrive -VMName $name)
    if ($dvd.Count -ne 1) { throw 'Expected exactly one virtual DVD drive.' }
    Set-VMDvdDrive -VMDvdDrive $dvd[0] -Path $iso
    $dvd = Get-VMDvdDrive -VMName $name
    Set-VMFirmware -VMName $name -FirstBootDevice $dvd
    if ($dvd.Path -ine $iso) { throw 'Installation media did not attach.' }
    $result.sha256 = $hash
    $result.status = 'AttachedVerified'
    if ($StartSetup) {
        $viewer = Join-Path ([Environment]::SystemDirectory) 'vmconnect.exe'
        $null = Start-Process -FilePath $viewer -ArgumentList ('localhost "' + $name + '"') -WindowStyle Normal
        Start-Sleep -Seconds 2
        $null = Start-VM -Name $name
        $result.vmState = [string](Get-VM -Name $name).State
        if ($result.vmState -ne 'Running') { throw 'VM did not start.' }
        $result.status = 'StartedVerified'
    }
} catch {
    $result.status='Failed'
    $result.error=$_.Exception.Message
} finally {
    $result | ConvertTo-Json | Set-Content -LiteralPath $out -Encoding UTF8
}
if ($result.status -notin 'AttachedVerified','StartedVerified') { exit 1 }

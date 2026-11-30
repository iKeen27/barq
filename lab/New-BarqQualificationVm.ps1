#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$name = 'Barq-Windows11Pro-Lab'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) '.verification\Windows11Pro-VM'
$null = [IO.Directory]::CreateDirectory($root)
$resultPath = Join-Path $root 'provisioning.json'
$disk = Join-Path $root 'Barq-Windows11Pro-Lab.vhdx'
$evidence = [ordered]@{name=$name; status='Started'; error=$null}
try {
    if (Get-VM -Name $name -ErrorAction SilentlyContinue) { throw 'A VM with this name already exists.' }
    if ([IO.File]::Exists($disk)) { throw 'The intended lab disk already exists.' }
    $null = New-VM -Name $name -Generation 2 -MemoryStartupBytes 4GB -Path $root -NewVHDPath $disk -NewVHDSizeBytes 64GB
    Set-VMProcessor -VMName $name -Count 2
    Set-VM -Name $name -AutomaticCheckpointsEnabled $false
    Set-VMFirmware -VMName $name -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows
    Set-VMKeyProtector -VMName $name -NewLocalKeyProtector
    Enable-VMTPM -VMName $name
    $null = Add-VMDvdDrive -VMName $name
    $security = Get-VMSecurity -VMName $name
    $vm = Get-VM -Name $name
    $firmware = Get-VMFirmware -VMName $name
    $adapter = @(Get-VMNetworkAdapter -VMName $name)
    $evidence.generation=$vm.Generation
    $evidence.state=[string]$vm.State
    $evidence.secureBoot=[string]$firmware.SecureBoot
    $evidence.tpm=[bool]$security.TpmEnabled
    $evidence.memoryBytes=$vm.MemoryStartup
    $evidence.automaticCheckpointsEnabled=$vm.AutomaticCheckpointsEnabled
    $evidence.processors=(Get-VMProcessor -VMName $name).Count
    $evidence.diskBytes=(Get-VHD -Path $disk).Size
    $evidence.connectedAdapters=@($adapter | Where-Object SwitchName).Count
    if ($evidence.generation -ne 2 -or $evidence.state -ne 'Off' -or $evidence.secureBoot -ne 'On' -or
        !$evidence.tpm -or $evidence.automaticCheckpointsEnabled -or $evidence.memoryBytes -lt 4GB -or $evidence.processors -lt 2 -or
        $evidence.diskBytes -lt 64GB -or $evidence.connectedAdapters -ne 0) {
        throw 'The new VM configuration did not match the expected isolated lab.'
    }
    $evidence.status='Verified'
} catch {
    $evidence.status='Failed'
    $evidence.error=$_.Exception.Message
} finally {
    $evidence | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
}
if ($evidence.status -ne 'Verified') { exit 1 }

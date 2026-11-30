#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param([ValidateSet('Inspect','ApplyBalanced','Restore')][string]$Action='Inspect',[guid]$Expected)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'lib\Barq.Inspect.psm1')
$powercfg = Join-Path ([Environment]::SystemDirectory) 'powercfg.exe'
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\PowerPlanRecovery'
$backup = Join-Path $root 'Original.bin'
$guard = Join-Path $PSScriptRoot 'lab\PowerPlanQualification.ps1'

function Get-InstalledPowerPlans {
    $lines = & $powercfg /list
    if ($LASTEXITCODE -ne 0) { throw 'Power plan inventory failed.' }
    foreach ($line in $lines) {
        $id = ConvertFrom-BarqPowerPlan $line
        if (!$id) { continue }
        $name = [regex]::Match($line,'\((.*)\)\s*\*?\s*$').Groups[1].Value
        [pscustomobject]@{id=$id; name=$name}
    }
}

function Test-PowerPlanAccess([string[]]$Plans) {
    if (!('Barq.PowerPlanAccess' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Barq {
    public static class PowerPlanAccess {
        [DllImport("powrprof.dll", EntryPoint = "PowerSettingAccessCheck")]
        public static extern uint CheckActiveScheme(uint access, IntPtr scheme);

        [DllImport("powrprof.dll", EntryPoint = "PowerSettingAccessCheck")]
        public static extern uint CheckScheme(uint access, ref Guid scheme);
    }
}
'@
    }
    if ([Barq.PowerPlanAccess]::CheckActiveScheme(19,[IntPtr]::Zero) -ne 0) { return $false }
    foreach ($plan in $Plans) {
        $id = [guid]$plan
        if ([Barq.PowerPlanAccess]::CheckScheme(16,[ref]$id) -ne 0) { return $false }
    }
    return $true
}

$approved = $false
$lab = [IO.File]::Exists($guard) -and !($PSScriptRoot -ieq $root -and $Action -eq 'Restore')
try {
    if ($lab) {
        . $guard
        Assert-BarqPowerPlanQualification
        $approved = $true
    } else {
        $build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild)
        $product = Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions' -Name ProductType
        $approved = $build -ge 22000 -and $product -ceq 'WinNT'
    }
} catch { if ($Action -ne 'Inspect') { throw } }
if ($Action -eq 'Inspect') {
    $active = Get-BarqPowerPlan
    $plans = @()
    try { $plans = @(Get-InstalledPowerPlans) } catch {}
    $saved = [IO.File]::Exists($backup)
    $known = $approved -and $active.powerPlan -and $plans.Count -gt 0 -and $active.powerPlan -in $plans.id
    $canApply = $false
    $canRestore = $false
    if ($known) {
        try {
            $canApply = !$saved -and $active.powerPlan -ne $balanced -and $balanced -in $plans.id -and
                (Test-PowerPlanAccess @($active.powerPlan,$balanced))
            $canRestore = $saved -and (Test-PowerPlanAccess @($active.powerPlan))
        } catch {}
    }
    return [pscustomobject]@{active=$active.powerPlan; status=$active.status; plans=$plans; balanced=$balanced;
        canApply=$canApply; canRestore=$canRestore; hasRecovery=$saved}
}
if (!$approved) { throw 'Power plan Apply is unavailable on this device.' }
if ($Action -eq 'ApplyBalanced' -and !$PSBoundParameters.ContainsKey('Expected')) { throw 'Preview the active power plan first.' }
if ($Action -eq 'Restore' -and ![IO.File]::Exists($backup)) { return [pscustomobject]@{status='PowerPlanNoRecovery'} }
if (!$PSCmdlet.ShouldProcess('Active Windows power plan',$Action)) { return }

Add-Type -AssemblyName System.Security
$null = [IO.Directory]::CreateDirectory($root)
$lock = [IO.File]::Open((Join-Path $root 'Operation.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $current = (Get-BarqPowerPlan).powerPlan
    $plans = @(Get-InstalledPowerPlans)
    if (!$current -or !$plans.Count -or $current -notin $plans.id) { throw 'Could not identify the current installed power plan.' }
    $machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
    if ($Action -eq 'ApplyBalanced') {
        if ($current -ine $Expected.ToString()) { return [pscustomobject]@{status='PowerPlanChanged'} }
        if ([IO.File]::Exists($backup)) { return [pscustomobject]@{status='PowerPlanRestoreFirst'} }
        if ($current -eq $balanced -or $balanced -notin $plans.id) { return [pscustomobject]@{status='PowerPlanTargetUnavailable'} }
        $target = $balanced
        if (!(Test-PowerPlanAccess @($current,$target))) { return [pscustomobject]@{status='PowerPlanRestricted'} }
        $null = [IO.Directory]::CreateDirectory((Join-Path $root 'lib'))
        $recoveryFiles = @('PowerPlan.ps1','lib\Barq.Inspect.psm1','lib\Barq.Common.psm1')
        if ($lab) {
            $null = [IO.Directory]::CreateDirectory((Join-Path $root 'lab'))
            $recoveryFiles += 'lab\PowerPlanQualification.ps1','lab\StartupAppGuestGuard.ps1'
        }
        foreach ($file in $recoveryFiles) {
            $source = Join-Path $PSScriptRoot $file
            $destination = Join-Path $root $file
            if ($source -ine $destination) { [IO.File]::Copy($source,$destination,$true) }
            if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $destination).Hash) { throw 'Could not verify the independent recovery copy.' }
        }
        $record = @{schema=1; original=$current; applied=$target; machine=$machine}
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
        $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes,$null,'CurrentUser')
        $temporary = "$backup.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            try { $stream.Write($encrypted,0,$encrypted.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            [IO.File]::Move($temporary,$backup)
        } finally { [IO.File]::Delete($temporary) }
    } else {
        if (![IO.File]::Exists($backup)) { return [pscustomobject]@{status='PowerPlanNoRecovery'} }
        if ([IO.FileInfo]::new($backup).Length -gt 4096) { throw 'Invalid power plan recovery record.' }
        $bytes = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($backup),$null,'CurrentUser')
        $record = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($record.schema -ne 1 -or $record.machine -cne $machine -or $record.applied -cne $balanced -or
            $record.original -eq $balanced -or $record.original -notin $plans.id) { throw 'The original power plan could not be verified.' }
        if ($current -cnotin $record.original,$record.applied) { return [pscustomobject]@{status='PowerPlanChanged'} }
        $target = $record.original
    }
    if ((Get-BarqPowerPlan).powerPlan -cne $current) { return [pscustomobject]@{status='PowerPlanChanged'} }
    if (!(Test-PowerPlanAccess @($current,$target))) { return [pscustomobject]@{status='PowerPlanRestricted'} }
    if ($current -cne $target) {
        & $powercfg /setactive $target | Out-Null
        if ($LASTEXITCODE -ne 0 -or (Get-BarqPowerPlan).powerPlan -cne $target) { throw 'Power plan activation could not be verified.' }
    }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root "Restored-$([guid]::NewGuid().ToString('N')).bin"))
        return [pscustomobject]@{status='PowerPlanRestored'}
    }
    return [pscustomobject]@{status='PowerPlanApplied'}
} finally { $lock.Dispose() }

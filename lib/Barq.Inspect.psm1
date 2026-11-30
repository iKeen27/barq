#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Common.psm1')

function ConvertFrom-BarqPowerPlan([string]$Output) {
    # Adapted from historical Barq-Maintenance Get-BarqPowerPlan. Keep the language-neutral GUID.
    $match = [regex]::Match($Output, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if ($match.Success) { return $match.Value.ToLowerInvariant() }
}

function Get-BarqPowerPlan {
    $process = $null
    try {
        $exe = Join-Path ([Environment]::SystemDirectory) 'powercfg.exe'
        $info = [Diagnostics.ProcessStartInfo]::new($exe, '/getactivescheme')
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($info)
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(3000)) { $process.Kill(); return @{status='Unavailable'; powerPlan=$null} }
        if ($process.ExitCode -ne 0) {
            $status = if ($process.ExitCode -eq 5) { 'AccessDenied' } else { 'Unavailable' }
            return @{status=$status; powerPlan=$null}
        }
        $guid = ConvertFrom-BarqPowerPlan $stdout.Result
        if ($guid) { return @{status='Observed'; powerPlan=$guid} }
        return @{status='Unknown'; powerPlan=$null}
    } catch {
        return @{status=(Get-BarqFailureStatus $_); powerPlan=$null}
    } finally {
        if ($process) { $process.Dispose() }
    }
}

function Get-BarqInspect {
    $build = [Environment]::OSVersion.Version.Build
    $os = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $ubr = Get-BarqProperty $os 'UBR'
    $edition = Get-BarqProperty $os 'EditionID'
    $editionGroup = switch -Regex ($edition) {
        '^Professional$' { 'Pro'; break }
        '^Core$' { 'Home'; break }
        default { 'Other' }
    }
    $architecture = [Environment]::GetEnvironmentVariable('PROCESSOR_ARCHITEW6432')
    if (!$architecture) { $architecture = [Environment]::GetEnvironmentVariable('PROCESSOR_ARCHITECTURE') }
    $architecture = switch ($architecture) {
        'AMD64' { 'x64' }
        'ARM64' { 'arm64' }
        'x86' { 'x86' }
        default { 'Unknown' }
    }
    $power = Get-BarqPowerPlan
    $powerSource = 'Unknown'
    if ('BarqPower' -as [type]) {
        $powerSource = [BarqPower]::Read()
    } else {
        try {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System.Runtime.InteropServices;
public static class BarqPower
{
    [StructLayout(LayoutKind.Sequential)]
    private struct PowerStatus
    {
        public byte AC, Battery, Charge, Saver;
        public uint Lifetime, FullLifetime;
    }
    [DllImport("kernel32.dll")]
    private static extern bool GetSystemPowerStatus(out PowerStatus status);
    public static string Read()
    {
        PowerStatus status;
        if (!GetSystemPowerStatus(out status)) return "Unknown";
        if (status.AC == 1) return "AC";
        if (status.AC == 0) return "Battery";
        return "Unknown";
    }
}
'@
            $powerSource = [BarqPower]::Read()
        } catch {}
    }
    [pscustomobject]@{
        windowsBuild=$build; windowsRevision=$ubr; edition=$editionGroup; architecture=$architecture
        logicalProcessors=[Environment]::ProcessorCount
        powerPlanStatus=$power.status; powerPlan=$power.powerPlan; powerSource=$powerSource
    }
}

Export-ModuleMember -Function Get-BarqInspect,ConvertFrom-BarqPowerPlan,Get-BarqPowerPlan

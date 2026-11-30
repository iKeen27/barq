#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='Medium')]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$null = Get-BarqCleanupGuestRoot
$guest = Get-BarqStartupAppGuest -HyperVGuest
$expected = Join-Path $guest.root 'App\Everything.exe'
$digest = '4C994DA9C376CE264FB4F0B8A46D76ABAD3CE160D0CB8AA85883867EBC725FD4'
Assert-BarqCleanupLabDirectory (Split-Path $expected -Parent)
Assert-BarqCleanupLabDirectory $guest.results
if (([IO.File]::GetAttributes($expected) -band [IO.FileAttributes]::ReparsePoint) -or
    (Get-FileHash -LiteralPath $expected -Algorithm SHA256).Hash -cne $digest) { throw 'Qualified Everything binary required.' }

$session = [Diagnostics.Process]::GetCurrentProcess().SessionId
$matches = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue |
    Where-Object { $_.SessionId -eq $session -and $_.Path -ieq $expected })
if ($matches.Count -ne 1) { throw 'Expected one qualified Everything process in the active session.' }
$target = $matches[0]
try {
    # Keep a handle to the same process throughout the experiment, even if the PID is reused.
    $handle = $target.Handle
    $start = $target.StartTime.ToUniversalTime()
    $details = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$($target.Id)"
    $owner = Invoke-CimMethod -InputObject $details -MethodName GetOwnerSid
    if ($target.HasExited -or $details.ExecutablePath -ine $expected -or $owner.ReturnValue -ne 0 -or $owner.Sid -ne $guest.sid) {
        throw 'The selected process identity changed or belongs to another account.'
    }

    if (!('Barq.PriorityCheck' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Barq {
    public static class PriorityCheck {
        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern uint GetPriorityClass(IntPtr process);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool SetPriorityClass(IntPtr process, uint priority);

        public static uint Read(IntPtr process) {
            uint priority = GetPriorityClass(process);
            if (priority == 0) throw new Win32Exception(Marshal.GetLastWin32Error());
            return priority;
        }

        public static void Write(IntPtr process, uint priority) {
            if (!SetPriorityClass(process, priority)) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
    }
}
'@
    }
    $before = [Barq.PriorityCheck]::Read($handle)
    if ($before -ne [uint32][Diagnostics.ProcessPriorityClass]::Normal) { throw 'Expected Normal priority before the experiment.' }
    if (!$PSCmdlet.ShouldProcess('Everything in the offline Hyper-V lab','Try BelowNormal briefly and restore the original priority')) { return }

    $null = [IO.Directory]::CreateDirectory($guest.results)
    $recordPath = Join-Path $guest.results ("priority-$([guid]::NewGuid().ToString('N')).json")
    $record = [ordered]@{status='Prepared'; application='Everything'; startUtc=$start.ToString('o'); before='Normal'; during=$null; after=$null}
    $record | ConvertTo-Json | Set-Content -LiteralPath $recordPath -Encoding UTF8
    $lower = [uint32][Diagnostics.ProcessPriorityClass]::BelowNormal
    $changed = $false
    try {
        if ($target.HasExited -or [Barq.PriorityCheck]::Read($handle) -ne $before) { throw 'The process changed after the priority check.' }
        [Barq.PriorityCheck]::Write($handle,$lower)
        $changed = $true
        if ([Barq.PriorityCheck]::Read($handle) -ne $lower) { throw 'Could not verify BelowNormal.' }
        $record.during = 'BelowNormal'
        Start-Sleep -Seconds 2
    } finally {
        if ($changed -and !$target.HasExited) {
            if ([Barq.PriorityCheck]::Read($handle) -eq $lower) { [Barq.PriorityCheck]::Write($handle,$before) }
            $record.after = ([Diagnostics.ProcessPriorityClass][Barq.PriorityCheck]::Read($handle)).ToString()
        }
        $record.status = if ($record.during -eq 'BelowNormal' -and $record.after -eq $record.before) {'Verified'} else {'Unverified'}
        $record | ConvertTo-Json | Set-Content -LiteralPath $recordPath -Encoding UTF8
    }
    $record | ConvertTo-Json
    if ($record.status -ne 'Verified') { throw 'The same process and its original priority could not be verified after the experiment.' }
} finally { $target.Dispose() }

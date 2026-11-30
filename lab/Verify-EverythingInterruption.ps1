#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$null = Get-BarqCleanupGuestRoot
$guest = Get-BarqStartupAppGuest -HyperVGuest
$control = Join-Path $PSScriptRoot 'EverythingStartupControl.ps1'
$controlHash = (Get-FileHash -LiteralPath $control).Hash
$run = Join-Path $guest.results "Interruption-$([guid]::NewGuid().ToString('N'))"
Assert-BarqCleanupLabDirectory $run
$null = [IO.Directory]::CreateDirectory($run)
$source = [IO.File]::ReadAllText($control)

function Get-CurrentStartupEntry {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Run',$false)
    try {
        if (!$key -or 'Everything' -notin $key.GetValueNames()) { return $null }
        [pscustomobject]@{
            value=$key.GetValue('Everything',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            kind=$key.GetValueKind('Everything')
        }
    } finally { if ($key) { $key.Dispose() } }
}

$initial = & $control -Action Inspect -HyperVGuest
if ($initial.status -cne 'EligibleForLab') { throw 'Expected the qualified Everything startup entry.' }
$original = Get-CurrentStartupEntry
$scenarios = @(
    @{name='AfterBackup'; marker='        $key.DeleteValue($entryName,$true)'; exitCode=73; expectedRestore='OriginalAlreadyPresent'},
    @{name='AfterRemoval'; marker='        $status = if (Read-Entry $key)'; exitCode=74; expectedRestore='RestoreVerified'}
)

$evidence = @(foreach ($scenario in $scenarios) {
    $worker = Join-Path $run $scenario.name
    $parked = "$worker-moved"
    $null = [IO.Directory]::CreateDirectory($worker)
    $guard = Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1'
    [IO.File]::Copy($guard,(Join-Path $worker 'StartupAppGuestGuard.ps1'))
    [IO.File]::Copy($control,(Join-Path $worker 'RecoverySource.ps1'))
    $instrumented = $source.Replace('$PSCommandPath','(Join-Path $PSScriptRoot ''RecoverySource.ps1'')')
    $index = $instrumented.IndexOf($scenario.marker,[StringComparison]::Ordinal)
    if ($index -lt 0 -or $index -ne $instrumented.LastIndexOf($scenario.marker,[StringComparison]::Ordinal)) {
        throw "Interruption point could not be identified for $($scenario.name)."
    }
    $stop = ('        [Environment]::Exit({0})' -f $scenario.exitCode) + [Environment]::NewLine
    $trial = Join-Path $worker 'EverythingStartupControl.ps1'
    [IO.File]::WriteAllText($trial,$instrumented.Insert($index,$stop))
    $preview = & $trial -Action Preview -HyperVGuest
    if ($preview.status -cne 'PreviewSaved') { throw 'The startup preview was not created.' }

    $recovery = Join-Path (Join-Path $guest.root 'Recovery') $preview.id
    $durable = Join-Path $recovery 'EverythingStartupControl.ps1'
    $observed = $null
    $restored = $null
    try {
        $engine = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        $command = '& ''{0}'' -Action Apply -HyperVGuest -Id {1} -Confirm:$false' -f $trial.Replace("'","''"),$preview.id
        $child = Start-Process -FilePath $engine -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -Command "' + $command + '"') `
            -WindowStyle Hidden -PassThru
        try {
            if (!$child.WaitForExit(15000)) {
                $child.Kill()
                $child.WaitForExit()
                throw 'The test worker did not reach its interruption point.'
            }
            if ($child.ExitCode -ne $scenario.exitCode) { throw "Unexpected test-worker exit code $($child.ExitCode)." }
        } finally { $child.Dispose() }

        if (![IO.File]::Exists((Join-Path $recovery 'Original.bin')) -or
            (Get-FileHash -LiteralPath $durable).Hash -cne $controlHash) { throw 'Independent recovery was not durably saved.' }
        $current = Get-CurrentStartupEntry
        if ($scenario.name -ceq 'AfterBackup') {
            if (!$current -or $current.value -cne $original.value -or $current.kind -ne $original.kind) {
                throw 'The original entry changed before the removal step.'
            }
            $observed = 'OriginalPresent'
        } else {
            if ($current) { throw 'The startup entry was still present after the removal step.' }
            $observed = 'Absent'
        }
        if (![IO.Path]::GetFullPath($worker).StartsWith($run + '\',[StringComparison]::OrdinalIgnoreCase) -or
            ![IO.Path]::GetFullPath($parked).StartsWith($run + '\',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'The test worker directory left its run directory.'
        }
        [IO.Directory]::Move($worker,$parked)
    } finally {
        if ([IO.File]::Exists((Join-Path $recovery 'Original.bin')) -and [IO.File]::Exists($durable) -and
            (Get-FileHash -LiteralPath $durable).Hash -ceq $controlHash) {
            $restored = & $durable -Action Restore -Id $preview.id -HyperVGuest -Confirm:$false
        }
    }
    $current = Get-CurrentStartupEntry
    if (!$restored -or $restored.status -cne $scenario.expectedRestore -or !$current -or
        $current.value -cne $original.value -or $current.kind -ne $original.kind -or [IO.Directory]::Exists($worker)) {
        throw "Exact startup recovery verification failed for $($scenario.name)."
    }
    [pscustomobject]@{point=$scenario.name; entryAfterStop=$observed; recovery=$restored.status; exactValueAndType='Verified'}
})

$evidence | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $run 'verification.json') -Encoding UTF8
$evidence | Format-Table -AutoSize

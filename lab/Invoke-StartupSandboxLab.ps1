#requires -Version 5.1
[CmdletBinding()]
param([ValidateSet('Start','Resume')][string]$Stage = 'Start')

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    if (($identity.Name -split '\\')[-1] -cne 'WDAGUtilityAccount') {
        throw 'The startup lab can restart only the Windows Sandbox guest.'
    }
} finally { $identity.Dispose() }

$results = 'C:\BarqLabResults'
if (![IO.Directory]::Exists($results)) { throw 'The guest results folder is missing.' }
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\Phase02Lab'
$extract = Join-Path $root 'Extracted Barq'
$moved = Join-Path $root 'Extracted Barq moved away'
$recovery = Join-Path $root 'Recovery'
$runOnce = 'Software\Microsoft\Windows\CurrentVersion\RunOnce'
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
$pending = Join-Path $results 'before-restart.json'
$completed = Join-Path $results 'after-restart.json'

function Write-Evidence([string]$Path, $Value) {
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::WriteAllText($temp,($Value | ConvertTo-Json -Depth 4))
    [IO.File]::Move($temp,$Path)
}
function Assert-Result($Actual, [string]$Expected) {
    if ($Actual -ne $Expected) { throw "Expected $Expected." }
}

function Assert-LabRejection([string]$Message, [scriptblock]$Run) {
    try { & $Run | Out-Null } catch {
        if ($_.Exception.Message -like "*$Message*") { return }
        throw
    }
    throw "Expected lab rejection: $Message."
}

function Test-RegistryRecovery([string]$ScriptPath) {
    $run = 'Software\Microsoft\Windows\CurrentVersion\Run'
    $name = 'BarqPhase02LabMarker'
    $changed = 'BarqPhase02FixtureConflict'
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($run,$true)
    if (!$key) { throw 'The synthetic Run entry is unavailable.' }
    $raw = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
    try {
        $value = $key.GetValue($name,$null,$raw)
        $kind = $key.GetValueKind($name)
        $key.SetValue($name,$changed,[Microsoft.Win32.RegistryValueKind]::String)
        Assert-LabRejection 'preview and current entry must match' { & $ScriptPath Apply }
        Assert-Result ($key.GetValue($name,$null,$raw)) $changed
        $key.SetValue($name,$value,$kind)
        Assert-LabRejection 'Simulated interruption after durable backup' { & $ScriptPath Apply -InterruptAt AfterBackup }
        if (!( & $ScriptPath Status ).BackupAvailable) { throw 'The interrupted operation lost its backup.' }
        Assert-Result ((& $ScriptPath Status).Entry) 'Expected'
        Assert-LabRejection 'Simulated interruption after target removal' { & $ScriptPath Apply -InterruptAt AfterChange }
        Assert-Result ((& $ScriptPath Status).Entry) 'Absent'
        $key.SetValue($name,$changed,[Microsoft.Win32.RegistryValueKind]::String)
        Assert-LabRejection 'Restore conflicts with a changed entry' { & $ScriptPath Restore }
        Assert-Result ($key.GetValue($name,$null,$raw)) $changed
        $key.DeleteValue($name,$true)
        Assert-Result (& $ScriptPath Restore) 'RestoreVerified'
        Assert-Result ($key.GetValue($name,$null,$raw)) $value
        Assert-Result ($key.GetValueKind($name).ToString()) $kind.ToString()
    } finally { $key.Dispose() }
}

try {
    if ($Stage -eq 'Start') {
        # Windows may run the configured LogonCommand on subsequent sign-ins.
        if ([IO.File]::Exists($pending) -or [IO.File]::Exists($completed)) { return }
        if ([IO.Directory]::Exists($root)) { throw 'Start the lab in a fresh guest.' }
        $null = [IO.Directory]::CreateDirectory($extract)
        $script = Join-Path $extract 'StartupRecovery.ps1'
        [IO.File]::Copy((Join-Path $PSScriptRoot 'StartupRecovery.ps1'),$script,$false)
        Assert-Result (& $script Seed) 'SeedVerified'
        Assert-Result (& $script Preview) 'PreviewSaved'
        [IO.File]::Copy((Join-Path $PSScriptRoot 'Write-StartupMarker.ps1'),(Join-Path $recovery 'Write-StartupMarker.ps1'),$false)
        Test-RegistryRecovery $script
        Assert-Result (& $script Apply) 'DisableVerified'
        $state = & $script Status
        Assert-Result $state.Entry 'Absent'
        if (!$state.BackupAvailable -or $state.MarkerPresent) { throw 'Unexpected startup lab state.' }
        $labPrefix = [IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
        $sourceFolder = [IO.Path]::GetFullPath($extract)
        $movedFolder = [IO.Path]::GetFullPath($moved)
        if (!$sourceFolder.StartsWith($labPrefix,[StringComparison]::OrdinalIgnoreCase) -or
            !$movedFolder.StartsWith($labPrefix,[StringComparison]::OrdinalIgnoreCase)) {
            throw 'The folder move must stay in the guest lab root.'
        }
        [IO.Directory]::Move($sourceFolder,$movedFolder)
        $runner = Join-Path $recovery 'Invoke-StartupSandboxLab.ps1'
        [IO.File]::Copy($PSCommandPath,$runner,$false)

        # Run only the continuation on the next sign-in. The lab has no resident service.
        $ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        $resume = '"{0}" -NoProfile -ExecutionPolicy Bypass -File "{1}" -Stage Resume' -f $ps,$runner
        if ($resume.Length -gt 260) { throw 'The guest continuation exceeds the RunOnce command size.' }
        $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($runOnce)
        try {
            $key.SetValue('BarqPhase02Resume',$resume,[Microsoft.Win32.RegistryValueKind]::String)
            $key.Flush()
        } finally { $key.Dispose() }
        Write-Evidence $pending @{
            stage='DisableVerified'; bootUtc=$boot; extractedFolderMoved=$true
            changedTargetPreserved=$true; interruptedApplyRecovered=$true
        }
        Restart-Computer
        return
    }

    $expectedRunner = Join-Path $recovery 'Invoke-StartupSandboxLab.ps1'
    if ($PSCommandPath -ine $expectedRunner -or [IO.Directory]::Exists($extract)) {
        throw 'Resume must run from the durable recovery location after moving the extracted folder.'
    }
    $checkpoint = [IO.File]::ReadAllText($pending) | ConvertFrom-Json
    if ($checkpoint.bootUtc -eq $boot) { throw 'Guest boot time did not change.' }
    $restore = Join-Path $recovery 'StartupRecovery.ps1'
    $disabled = & $restore Status
    Assert-Result $disabled.Entry 'Absent'
    if (!$disabled.BackupAvailable -or $disabled.MarkerPresent) { throw 'Guest reboot did not preserve the disabled state.' }
    Assert-Result (& $restore Restore) 'RestoreVerified'
    Assert-Result ((& $restore Status).Entry) 'Expected'
    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    $desktop = [bool]@(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session).Count
    Write-Evidence $completed @{
        stage='RestoreVerified'; bootUtc=$boot; startupStillDisabledAfterRestart=$true
        durableRecoveryUsed=$true; explorerObservedInGuestSession=$desktop
    }
    Restart-Computer
} catch {
    $errorFile = Join-Path $results ("failure-$Stage.json")
    if (![IO.File]::Exists($errorFile)) {
        Write-Evidence $errorFile @{stage=$Stage; message=$_.Exception.Message}
    }
    throw
}

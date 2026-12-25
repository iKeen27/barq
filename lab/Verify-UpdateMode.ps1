#requires -Version 5.1
#requires -RunAsAdministrator
# Changes how Windows Update behaves, so it runs on a disposable GitHub Actions runner only.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Run this only on a disposable GitHub Actions runner.' }
$engine = Join-Path (Split-Path $PSScriptRoot -Parent) 'desktop\UpdateMode.ps1'
$source = [IO.File]::ReadAllText($engine)
if ($source.Contains([char]34)) { throw 'The elevated command line cannot carry double quotes.' }
$shell = Join-Path $PSHOME 'powershell.exe'
$problems = [Collections.Generic.List[string]]::new()
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$au = "$wu\AU"
$ux = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
function Confirm-That($What,$Condition) { if ($Condition) { Write-Host "ok   $What" } else { $problems.Add($What); Write-Host "FAIL $What" } }
function Read-Mode { & $engine | ConvertFrom-Json }
# Runs exactly as the host does: one inline command with the embedded text. The runner is already elevated.
function Set-Mode($To,$Token) {
    $script = "& {`r`n$source`r`n} -Action Set -To $To -Expected $Token"
    if ($script.Length -gt 30000) { throw 'The elevated command line is too long.' }
    $start = [Diagnostics.ProcessStartInfo]::new($shell,'-NoLogo -NoProfile -NonInteractive -Command "' + $script + '"')
    $start.UseShellExecute = $false
    $process = [Diagnostics.Process]::Start($start)
    if (!$process.WaitForExit(120000)) { $process.Kill(); return 'timeout' }
    $process.ExitCode
}
function Read-One($Path,$Name) {
    $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($key -and $key.GetValueNames() -contains $Name) { [string]$key.GetValueKind($Name) + ':' + $key.GetValue($Name) } else { 'absent' }
}
# Everything the engine may touch, read without the engine.
function Get-Snapshot {
    $lines = foreach ($path in $wu,$au,$ux) {
        $key = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
        if ($key) { foreach ($name in $key.GetValueNames() | Sort-Object) { if ($name -match 'Pause|Defer|Exclude|Target|ProductVersion|Access|DoNotConnect|NoAutoUpdate|AUOptions') { "$path|$name|" + (Read-One $path $name) } } }
    }
    $lines += foreach ($name in 'wuauserv','UsoSvc') { "$name|" + (Read-One "HKLM:\SYSTEM\CurrentControlSet\Services\$name" Start) }
    $lines -join "`n"
}

# Start from a known mix: the user asked to be told first, and updates are pinned to a version.
foreach ($path in $wu,$au,$ux) { if (!(Test-Path $path)) { $null = New-Item $path -Force } }
foreach ($path in $wu,$au,$ux) {
    foreach ($name in (Get-Item -LiteralPath $path).GetValueNames() -match 'Pause|Defer|Exclude|Target|ProductVersion|Access|DoNotConnect|NoAutoUpdate') { Remove-ItemProperty -LiteralPath $path -Name $name }
}
Set-ItemProperty $au AUOptions 2 -Type DWord
Set-ItemProperty $wu TargetReleaseVersion 1 -Type DWord
Set-ItemProperty $wu TargetReleaseVersionInfo '24H2'
foreach ($name in 'wuauserv','UsoSvc') { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$name" Start 3 -Type DWord }
$original = Get-Snapshot
$state = Read-Mode
Write-Host "Start: mode=$($state.mode) block=$($state.block) home=$($state.home)"
if ($state.block) { throw "The runner is blocked: $($state.block)" }
Confirm-That 'asking first is recognised' ($state.mode -eq 'Ask' -and $state.pinned -eq '24H2')

Confirm-That 'stale token refused' ((Set-Mode Off ('A' * 64)) -eq 1 -and (Get-Snapshot) -ceq $original)
Confirm-That 'off is accepted' ((Set-Mode Off $state.token) -eq 0)
$state = Read-Mode
Confirm-That 'off is reported' ($state.mode -eq 'Off' -and $state.policy -and $state.barq -eq 'Off')
Confirm-That 'pause lasts about 100 years' (([DateTime]$state.until - [DateTime]::UtcNow).TotalDays -gt 36000)
Confirm-That 'automatic updates policy is off' ((Read-One $au NoAutoUpdate) -ceq 'DWord:1')
Confirm-That 'undo file exists' (Test-Path -LiteralPath $state.undo)
# Windows reads the same policy through its own interface. 1 means automatic updates are disabled.
try { Write-Host "Windows reports NotificationLevel $((New-Object -ComObject Microsoft.Update.AutoUpdate).Settings.NotificationLevel)" } catch { Write-Host 'Windows Update interface not available' }

Confirm-That 'off to safe is accepted' ((Set-Mode Safe $state.token) -eq 0)
$state = Read-Mode
Confirm-That 'safe is reported and the pin stays' ($state.mode -eq 'Safe' -and $state.pinned -eq '24H2' -and !$state.until)
Confirm-That 'safe to on is accepted' ((Set-Mode On $state.token) -eq 0)
$state = Read-Mode
Confirm-That 'on is reported' ($state.mode -eq 'On' -and !$state.until -and (Read-One $au NoAutoUpdate) -ceq 'absent')
Confirm-That 'original is accepted' ((Set-Mode Original $state.token) -eq 0)
$state = Read-Mode
Confirm-That 'three switches later the first original returns' ((Get-Snapshot) -ceq $original)
Confirm-That 'record and undo file are cleared' (!$state.barq -and !(Test-Path -LiteralPath $state.undo))

# The undo file must work without Barq.
$null = Set-Mode Off $state.token
$state = Read-Mode
$import = Start-Process reg.exe -ArgumentList 'import',('"' + $state.undo + '"') -Wait -PassThru -WindowStyle Hidden
Confirm-That 'undo file restores the original' ($import.ExitCode -eq 0 -and (Get-Snapshot) -ceq $original -and !(Read-Mode).barq)

# A value something else changed later belongs to that change.
$null = Set-Mode Off (Read-Mode).token
Set-ItemProperty $au AUOptions 3 -Type DWord
Set-ItemProperty $ux PauseUpdatesExpiryTime '2050-01-01T00:00:00Z'
$null = Set-Mode Original (Read-Mode).token
Confirm-That 'later outside changes are kept' ((Read-One $au AUOptions) -ceq 'DWord:3' -and (Read-One $ux PauseUpdatesExpiryTime) -ceq 'String:2050-01-01T00:00:00Z' -and (Read-One $au NoAutoUpdate) -ceq 'absent')

# Turning updates on must clear blocks that another tool left behind.
Set-ItemProperty $au NoAutoUpdate 1 -Type DWord
Set-ItemProperty $wu DisableWindowsUpdateAccess 1 -Type DWord
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\wuauserv' Start 4 -Type DWord
$state = Read-Mode
Confirm-That 'blocks from another tool read as off' ($state.mode -eq 'Off' -and !$state.barq)
Confirm-That 'on clears them' ((Set-Mode On $state.token) -eq 0 -and (Read-Mode).mode -eq 'On' -and (Read-One 'HKLM:\SYSTEM\CurrentControlSet\Services\wuauserv' Start) -ceq 'DWord:3')

# A company server decides for its devices.
Set-ItemProperty $au UseWUServer 1 -Type DWord
$state = Read-Mode
Confirm-That 'managed devices are refused' ($state.block -eq 'Managed' -and (Set-Mode Off $state.token) -eq 1)
Remove-ItemProperty $au UseWUServer
if ($problems.Count) { throw ('Failed: ' + ($problems -join '; ')) }
'PASS: Windows Update switched on, safe and off, restored exactly, undone from the .reg file, and kept outside changes.'

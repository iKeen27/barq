#requires -Version 5.1
#requires -RunAsAdministrator
# Changes real registry values, so it runs on a disposable GitHub Actions runner only.
# Every tweak is applied, verified, restored and compared with its original values. A second pass undoes with the .reg file.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Run this only on a disposable GitHub Actions runner.' }
$engine = Join-Path (Split-Path $PSScriptRoot -Parent) 'desktop\RegistryTweaks.ps1'
$source = [IO.File]::ReadAllText($engine)
if ($source.Contains([char]34)) { throw 'The elevated command line cannot carry double quotes.' }
$shell = Join-Path $PSHOME 'powershell.exe'
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$problems = [Collections.Generic.List[string]]::new()

# Runs the machine scope exactly as the host does: one inline command with the embedded text. The runner is already elevated.
# The same shortening the host applies in SystemTools.Compact.
$compact = @([regex]::Replace($source,'(?s)#region account.*?#endregion account','').Split("`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ -and !$_.StartsWith('#') }) -join "`n"
function Invoke-Machine($Mode,$Items) {
    $script = "& {`r`n$compact`r`n} -Scope Machine -Action $Mode -Sid $sid -Items '$Items'"
    if ($script.Length -gt 32000) { throw 'The elevated command line is too long.' }
    $start = [Diagnostics.ProcessStartInfo]::new($shell,'-NoLogo -NoProfile -NonInteractive -Command "' + $script + '"')
    $start.UseShellExecute = $false
    $process = [Diagnostics.Process]::Start($start)
    $process.WaitForExit()
    $process.ExitCode
}
function Read-State($Scope,$Id) { (& $engine -Scope $Scope -Items $Id -Sid $sid)[$Id] }
function Get-Values($State) { @($State.changes | ForEach-Object { $_.path + '|' + $_.name + '|' + $_.before }) -join "`n" }
function Get-Keys($State) { @($State.changes | ForEach-Object { $_.path + '=' + (Test-Path -LiteralPath ('Registry::' + $_.path.Replace('HKLM\','HKEY_LOCAL_MACHINE\').Replace('HKCU\','HKEY_CURRENT_USER\').Replace('HKU\','HKEY_USERS\'))) }) -join "`n" }
function Confirm-That($Id,$What,$Condition) { if (!$Condition) { $problems.Add("${Id}: $What"); Write-Host "FAIL ${Id}: $What" } }
function Invoke-Change($Scope,$Mode,$States) {
    $items = @($States.Keys | ForEach-Object { $_ + ':' + $States[$_].token }) -join ','
    if ($Scope -eq 'Machine') { $null = Invoke-Machine $Mode $items } else { $null = & $engine -Scope Account -Action $Mode -Items $items }
}

# The runner image already holds these values. Give each tweak a different starting state so nothing is skipped.
Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' Value Allow
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\DiagTrack' Start 2 -Type DWord
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' HiberbootEnabled 1 -Type DWord
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' LongPathsEnabled 0 -Type DWord
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' HwSchMode 1 -Type DWord
Remove-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel' GlobalTimerResolutionRequests -ErrorAction SilentlyContinue
# Auto HDR shares this string with the windowed games tokens and must survive.
$null = New-Item 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' -Force
Set-ItemProperty 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' DirectXUserGlobalSettings 'AutoHDREnable=1;SwapEffectUpgradeEnable=0;'
foreach ($pair in @('StickyKeys','510'),@('Keyboard Response','126'),@('ToggleKeys','62')) { Set-ItemProperty ('HKCU:\Control Panel\Accessibility\' + $pair[0]) Flags $pair[1] }
foreach ($name in 'NoAutoRebootWithLoggedOnUsers','AUOptions','NoAutoUpdate') { Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' $name -ErrorAction SilentlyContinue }
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' AllowTelemetry -ErrorAction SilentlyContinue
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' HibernateEnabled 1 -Type DWord
$null = New-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Force
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' Enabled 1 -Type DWord
Set-ItemProperty 'Registry::HKEY_USERS\.DEFAULT\Control Panel\Keyboard' InitialKeyboardIndicators '0'
foreach ($path in 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata') { Remove-ItemProperty $path PreventDeviceMetadataFromNetwork -ErrorAction SilentlyContinue }
Remove-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' RealTimeIsUniversal -ErrorAction SilentlyContinue
# Brave tweaks only show when Brave exists. An empty file is enough for that check.
$null = New-Item (Join-Path $env:ProgramFiles 'BraveSoftware\Brave-Browser\Application\brave.exe') -ItemType File -Force

# The server image lacks several client services and tasks. An inert stand-in proves the switch without starting anything.
$tables = [Management.Automation.Language.Parser]::ParseInput($source,[ref]$null,[ref]$null).EndBlock.Statements | Where-Object { $_ -is [Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -in '$serviceTweaks','$taskTweaks' }
foreach ($table in $tables) { . ([scriptblock]::Create($table.Extent.Text)) }
foreach ($name in @($serviceTweaks.Values | ForEach-Object { $_.Split(',') })) {
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $name
    if (!(Test-Path -LiteralPath $key)) { $null = New-Item $key }
    Set-ItemProperty -LiteralPath $key -Name Start -Value 3 -Type DWord
}
$idle = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c exit'
foreach ($name in @($taskTweaks.Values | ForEach-Object { $_.Split(',') })) {
    $full = ('\Microsoft\Windows\' + $name).Replace('\Windows\..','')
    $cut = $full.LastIndexOf('\') + 1
    $place = @{ TaskPath=$full.Substring(0,$cut); TaskName=$full.Substring($cut) }
    if (Get-ScheduledTask @place -ErrorAction SilentlyContinue) { $null = Enable-ScheduledTask @place } else { $null = Register-ScheduledTask @place -Action $idle }
}

# Settings reached another way must read as done. The table comes from the engine, so new entries are covered too.
$engineText = [Management.Automation.Language.Parser]::ParseInput($source,[ref]$null,[ref]$null)
foreach ($statement in $engineText.EndBlock.Statements) {
    if ($statement -is [Management.Automation.Language.AssignmentStatementAst] -and $statement.Left.Extent.Text -in '$policy','$control','$services','$user','$otherWays') { . ([scriptblock]::Create($statement.Extent.Text)) }
}
$ways = 0
foreach ($id in $otherWays.Keys) {
    $scope = if ($id -eq 'AdvertisingId') { 'Account' } else { 'Machine' }
    Confirm-That $id 'starts as not done' ((Read-State $scope $id).reason -ne 'TweakAlreadyApplied')
    foreach ($way in $otherWays[$id]) {
        $path,$name,$wanted = $way.Split('|')
        $native = 'Registry::' + $path.Replace('HKSID\',"HKEY_USERS\$sid\").Replace('HKLM\','HKEY_LOCAL_MACHINE\')
        $key = Get-Item -LiteralPath $native -ErrorAction SilentlyContinue
        $had = $key -and $key.GetValueNames() -contains $name
        $old = if ($had) { $key.GetValue($name) }
        if (!$key) { $null = New-Item $native -Force }
        Set-ItemProperty -LiteralPath $native -Name $name -Value ([int]$wanted.Split(':')[1]) -Type DWord
        Confirm-That $id "seen through $name" ((Read-State $scope $id).reason -eq 'TweakAlreadyApplied')
        if ($had) { Set-ItemProperty -LiteralPath $native -Name $name -Value $old } else { Remove-ItemProperty -LiteralPath $native -Name $name }
        if (!$key) { Remove-Item -LiteralPath $native }
        $ways++
    }
}
Write-Host "$ways equivalent settings recognised"

$tested = 0
foreach ($scope in 'Account','Machine') {
    $all = & $engine -Scope $scope -Sid $sid
    $ready = @($all.Keys | Where-Object { $all[$_].options.Count })
    foreach ($id in $all.Keys) { if ($id -notin $ready) { $problems.Add("${id}: not tested"); Write-Host "SKIP ${id}: $($all[$id].current) $($all[$id].reason)" } }
    if (!$ready.Count) { throw "Nothing to test in $scope." }
    foreach ($pass in 'Restore','RegFile') {
        $before = [ordered]@{}; $values = @{}; $keys = @{}
        foreach ($id in $ready) { $before[$id] = Read-State $scope $id; $values[$id] = Get-Values $before[$id]; $keys[$id] = Get-Keys $before[$id] }
        Invoke-Change $scope Apply $before
        $applied = [ordered]@{}
        foreach ($id in $ready) {
            $applied[$id] = Read-State $scope $id
            Confirm-That $id "$pass apply" ($applied[$id].current -eq 'TweakStateOn' -and $applied[$id].hasRecovery -and $applied[$id].canRestore)
            if ($id -eq 'WindowedFlip') { Confirm-That $id 'Auto HDR kept' ($applied[$id].changes[0].before -ceq 'String:AutoHDREnable=1;SwapEffectUpgradeEnable=1;VRROptimizeEnable=1;') }
            Confirm-That $id "$pass undo file" (Test-Path -LiteralPath $applied[$id].recovery)
        }
        if ($pass -eq 'Restore') { Invoke-Change $scope Restore $applied }
        else {
            foreach ($id in $ready) {
                $file = $applied[$id].recovery
                $import = if ($file.EndsWith('.cmd')) { Start-Process cmd.exe -ArgumentList ('/c ""' + $file + '""') -Wait -PassThru -WindowStyle Hidden }
                    else { Start-Process reg.exe -ArgumentList 'import',('"' + $file + '"') -Wait -PassThru -WindowStyle Hidden }
                Confirm-That $id 'reg import' ($import.ExitCode -eq 0)
            }
        }
        foreach ($id in $ready) {
            $after = Read-State $scope $id
            Confirm-That $id "$pass original values" ((Get-Values $after) -ceq $values[$id])
            Confirm-That $id "$pass record cleared" (!$after.hasRecovery)
            if ($pass -eq 'Restore') {
                Confirm-That $id 'no leftover keys' ((Get-Keys $after) -ceq $keys[$id])
                Confirm-That $id 'undo file removed' (!(Test-Path -LiteralPath $after.recovery))
            }
        }
    }
    # A value changed by something else after Apply must block Restore and stay untouched.
    $id = $ready[0]
    $state = Read-State $scope $id
    Invoke-Change $scope Apply ([ordered]@{$id=$state})
    $row = $state.changes[0]
    $native = $row.path.Replace('HKLM\','HKLM:\').Replace('HKCU\','HKCU:\')
    Set-ItemProperty -LiteralPath $native -Name $row.name -Value 7777 -Type DWord
    $conflict = Read-State $scope $id
    Confirm-That $id 'conflict is reported' (!$conflict.canRestore -and $conflict.reason -eq 'TweakExternalChange')
    try { Invoke-Change $scope Restore ([ordered]@{$id=$conflict}) } catch { $null = $_ }
    Confirm-That $id 'conflicting value kept' ((Get-ItemProperty -LiteralPath $native).($row.name) -eq 7777)
    # A stale token must be refused.
    $other = $ready[1]
    $stale = Read-State $scope $other
    $stale.token = 'A' * 64
    try { Invoke-Change $scope Apply ([ordered]@{$other=$stale}) } catch { $null = $_ }
    Confirm-That $other 'stale token refused' ((Read-State $scope $other).current -eq $stale.current)
    $tested += $ready.Count
    Write-Host "$scope tested: $($ready -join ' ')"
}
if ($problems.Count) { throw ('Failed: ' + ($problems -join '; ')) }
"PASS: $tested tweaks, services and tasks applied, verified, restored, undone from the saved file, plus conflict and stale-token refusal."

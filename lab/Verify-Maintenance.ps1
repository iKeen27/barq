#requires -Version 5.1
# Cleanup is checked on a synthetic folder anywhere. The parts that touch Windows run on a disposable GitHub Actions runner only.
$ErrorActionPreference = 'Stop'
$desktop = Join-Path (Split-Path $PSScriptRoot -Parent) 'desktop'
$shell = Join-Path $PSHOME 'powershell.exe'
$problems = [Collections.Generic.List[string]]::new()
function Confirm-That($What,$Condition) { if ($Condition) { Write-Host "ok   $What" } else { $problems.Add($What); Write-Host "FAIL $What" } }
foreach ($file in 'CleanupEngine.ps1','StartupEngine.ps1','host\RepairActions.ps1') {
    $text = [IO.File]::ReadAllText((Join-Path $desktop $file))
    Confirm-That "$file fits the elevated command line" (!$text.Contains([char]34) -and $text.Length -lt 29000)
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('BarqCleanup-' + [guid]::NewGuid().ToString('N'))
$old = [DateTime]::UtcNow.AddDays(-30)
function Add-File($Path,[switch]$Recent) {
    $full = Join-Path $base $Path
    $null = [IO.Directory]::CreateDirectory((Split-Path $full))
    [IO.File]::WriteAllBytes($full,[byte[]]::new(1000))
    if (!$Recent) { [IO.File]::SetCreationTimeUtc($full,$old); [IO.File]::SetLastWriteTimeUtc($full,$old); }
    $full
}
function Invoke-Engine([string[]]$Arguments) { (& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'CleanupEngine.ps1') -Base $base @Arguments | ConvertFrom-Json).items }
try {
    $gone = @(
        Add-File 'Local\Temp\old.tmp'
        Add-File 'Local\Temp\setup\deep\old.bin'
        Add-File 'Local\Google\Chrome\User Data\Default\Cache\Cache_Data\f_1'
        Add-File 'Local\Google\Chrome\User Data\Profile 2\Code Cache\js\a'
        Add-File 'Local\Google\Chrome\User Data\ShaderCache\data_1'
        Add-File 'Local\Mozilla\Firefox\Profiles\a.default\cache2\entries\x'
        Add-File 'Local\D3DSCache\a\b.bin'
        Add-File 'Roaming\discord\Cache\x'
    )
    $readOnly = Add-File 'Local\Temp\readonly.tmp'; [IO.File]::SetAttributes($readOnly,'ReadOnly'); $gone += $readOnly
    $kept = @(
        Add-File 'Local\Temp\new.tmp' -Recent
        Add-File 'Local\Temp\remoteIpMoProxy_x\module.psm1'
        Add-File 'Local\Google\Chrome\User Data\Default\Cookies'
        Add-File 'Local\Google\Chrome\User Data\Default\Login Data'
        Add-File 'Local\Google\Chrome\User Data\Default\Local Storage\leveldb\1'
        Add-File 'Local\Google\Chrome\User Data\Default\Service Worker\CacheStorage\1'
        Add-File 'Local\Google\Chrome\User Data\Extensions\Cache\1'
        Add-File 'Local\Mozilla\Firefox\Profiles\a.default\logins.json'
        Add-File 'Roaming\discord\Local Storage\1'
        Add-File 'Outside\document.txt'
        Add-File 'Outside\Cache\document.txt'
    )
    # An unpacked installer keeps old write times. Its creation time shows that it is new.
    $fresh = Add-File 'Local\Temp\just-unpacked.dll' -Recent; [IO.File]::SetLastWriteTimeUtc($fresh,$old); $kept += $fresh
    $locked = Add-File 'Local\Temp\locked.tmp'
    foreach ($name in 'setup\deep','setup') { [IO.Directory]::SetLastWriteTimeUtc((Join-Path $base ('Local\Temp\' + $name)),$old) }
    # Links that lead out of the allowed folders: one inside a root and one in place of a root.
    $null = New-Item -ItemType Junction -Path (Join-Path $base 'Local\Temp\link') -Target (Join-Path $base 'Outside')
    $null = [IO.Directory]::CreateDirectory((Join-Path $base 'Roaming\discordptb'))
    $null = New-Item -ItemType Junction -Path (Join-Path $base 'Roaming\discordptb\Cache') -Target (Join-Path $base 'Outside\Cache')

    $scan = Invoke-Engine @()
    Confirm-That 'scan removes nothing' (!@($gone + $kept | Where-Object { ![IO.File]::Exists($_) }).Count)
    $temp = $scan | Where-Object id -eq Temp
    Confirm-That 'scan measures old temporary files only' ($temp.files -eq 4 -and $temp.bytes -eq 4000 -and $temp.kept -ge 3)
    Confirm-That 'scan lists every browser profile' (($scan | Where-Object id -eq Chrome).files -eq 3)
    Confirm-That 'a linked cache folder is not a root' (($scan | Where-Object id -eq Discord).files -eq 1)
    $stream = [IO.File]::Open($locked,'Open','Read','None')
    try { $clean = Invoke-Engine '-Action','Clean','-Items','Temp,Chrome,Firefox,Discord,Shaders' } finally { $stream.Dispose() }
    Confirm-That 'every selected file is gone' (!@($gone | Where-Object { [IO.File]::Exists($_) }).Count)
    Confirm-That 'everything else is still there' (!@($kept | Where-Object { ![IO.File]::Exists($_) }).Count)
    $temp = $clean | Where-Object id -eq Temp
    Confirm-That 'a locked file is reported, not counted' ([IO.File]::Exists($locked) -and $temp.skipped -eq 1 -and $temp.files -eq 3 -and $temp.bytes -eq 3000)
    Confirm-That 'empty old folders go, roots stay' (![IO.Directory]::Exists((Join-Path $base 'Local\Temp\setup')) -and [IO.Directory]::Exists((Join-Path $base 'Local\Temp')))
    $ErrorActionPreference = 'Continue'
    $null = & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'CleanupEngine.ps1') -Base $base -Action Clean -Items 'Temp,Documents' 2>&1
    $ErrorActionPreference = 'Stop'
    Confirm-That 'an unknown item is refused' ($LASTEXITCODE -ne 0)
} finally {
    foreach ($link in 'Local\Temp\link','Roaming\discordptb\Cache') { $path = Join-Path $base $link; if ([IO.Directory]::Exists($path)) { [IO.Directory]::Delete($path,$false) } }
    if ([IO.Directory]::Exists($base)) { Remove-Item -LiteralPath $base -Recurse -Force }
}

if ($env:GITHUB_ACTIONS -eq 'true') {
    # Runs embedded text the way the host does. The runner is already elevated.
    function Invoke-Embedded($File,$Before,$After) {
        $script = $Before + [IO.File]::ReadAllText((Join-Path $desktop $File)) + $After
        $start = [Diagnostics.ProcessStartInfo]::new($shell,'-NoLogo -NoProfile -NonInteractive -Command "' + $script + '"')
        $start.UseShellExecute = $false
        $process = [Diagnostics.Process]::Start($start)
        $process.WaitForExit()
        $process.ExitCode
    }
    $folder = Join-Path $env:SystemRoot 'Temp\BarqFixture'
    $null = [IO.Directory]::CreateDirectory($folder)
    $aged = Join-Path $folder 'old.tmp'; $recent = Join-Path $folder 'new.tmp'
    foreach ($file in $aged,$recent) { [IO.File]::WriteAllBytes($file,[byte[]]::new(5000)) }
    [IO.File]::SetCreationTimeUtc($aged,$old); [IO.File]::SetLastWriteTimeUtc($aged,$old)
    $ticket = 'A' * 32
    $code = Invoke-Embedded 'CleanupEngine.ps1' "& {`r`n" "`r`n} -Scope Machine -Action Clean -Items 'WindowsTemp,Delivery,SystemDumps' -Ticket $ticket"
    $saved = (Get-ItemProperty HKLM:\SOFTWARE\Barq).LastCleanup | ConvertFrom-Json
    Confirm-That 'elevated cleanup finishes and reports' ($code -eq 0 -and $saved.ticket -ceq $ticket -and @($saved.items | Where-Object status -eq Cleaned).Count -eq 3)
    Confirm-That 'Windows Temp keeps recent files' (![IO.File]::Exists($aged) -and [IO.File]::Exists($recent))

    $run = 'Software\Microsoft\Windows\CurrentVersion\Run'; $approved = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    function Get-Entry { (& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'StartupEngine.ps1') | ConvertFrom-Json).items | Where-Object name -eq BarqFixture }
    function Get-Blob($Root) { $item = Get-Item "${Root}:\$approved" -ErrorAction SilentlyContinue; if ($item -and $item.GetValueNames() -contains 'BarqFixture') { [BitConverter]::ToString($item.GetValue('BarqFixture')) } else { 'absent' } }
    foreach ($case in @('HKCU','Account','absent'),@('HKLM','Machine','absent'),@('HKCU','Account','06-00-00-00-00-00-00-00-00-00-00-00'),@('HKLM','Machine','03-00-00-00-01-02-03-04-05-06-07-08')) {
        $root,$scope,$first = $case
        $name = "$scope startup from $first"
        # A fresh account can lack this key until its first program registers.
        if (!(Test-Path "${root}:\$run")) { $null = New-Item "${root}:\$run" -Force }
        Set-ItemProperty "${root}:\$run" BarqFixture 'C:\Windows\System32\notepad.exe'
        if ($first -ne 'absent') {
            $null = New-Item "${root}:\$approved" -Force
            Set-ItemProperty "${root}:\$approved" BarqFixture ([byte[]]@($first.Split('-') | ForEach-Object { [Convert]::ToByte($_,16) })) -Type Binary
        }
        $entry = Get-Entry
        $startsOn = $first -notlike '03*'
        Confirm-That "$name is read" ($entry.on -eq $startsOn -and !$entry.changed)
        foreach ($step in 1,2) {
            $to = if ($entry.on) { 'Off' } else { 'On' }
            if ($scope -eq 'Machine') { $code = Invoke-Embedded 'StartupEngine.ps1' "& {`r`n" "`r`n} -Scope Machine -Action Set -Id $($entry.id) -To $to -Expected $($entry.value)" }
            else { $null = & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'StartupEngine.ps1') -Action Set -Id $entry.id -To $to -Expected $entry.value; $code = $LASTEXITCODE }
            $stale = $entry.value
            $entry = Get-Entry
            if ($step -eq 1) {
                Confirm-That "$name switches" ($code -eq 0 -and $entry.on -ne $startsOn -and $entry.changed)
                # A request built from an older reading must be refused.
                $ErrorActionPreference = 'Continue'
                $null = & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'StartupEngine.ps1') -Action Set -Scope $scope -Id $entry.id -To On -Expected $stale 2>&1
                $ErrorActionPreference = 'Stop'
                Confirm-That "$name refuses a stale request" ($LASTEXITCODE -ne 0 -and (Get-Entry).value -ceq $entry.value)
            } else { Confirm-That "$name returns to the exact original" ($code -eq 0 -and (Get-Blob $root) -ceq $first -and !$entry.changed) }
        }
        Remove-ItemProperty "${root}:\$run" BarqFixture
        Remove-ItemProperty "${root}:\$approved" BarqFixture -ErrorAction SilentlyContinue
    }

    $job = Join-Path $env:SystemRoot 'System32\spool\PRINTERS\00001.SPL'
    if ((Get-Service Spooler).StartType -eq 'Disabled') {
        Confirm-That 'a switched off service is reported and left off' ((Invoke-Embedded 'host\RepairActions.ps1' "`$op='Printer'`r`n" '') -eq 8 -and (Get-Service Spooler).StartType -eq 'Disabled')
        Set-Service Spooler -StartupType Manual
    }
    [IO.File]::WriteAllText($job,'x')
    Confirm-That 'the print queue is cleared' ((Invoke-Embedded 'host\RepairActions.ps1' "`$op='Printer'`r`n" '') -eq 0 -and ![IO.File]::Exists($job) -and (Get-Service Spooler).Status -eq 'Running')
    foreach ($service in 'wuauserv','BITS','cryptsvc') { if ((Get-Service $service).StartType -eq 'Disabled') { Set-Service $service -StartupType Manual } }
    $code = Invoke-Embedded 'host\RepairActions.ps1' "`$op='UpdateReset'`r`n" ''
    $copies = @(Get-ChildItem $env:SystemRoot -Directory -Filter 'SoftwareDistribution.barq-*').Count
    Write-Host "UpdateReset exit $code, saved folders $copies"
    Confirm-That 'Windows Update gets a fresh folder' (($code -eq 0 -and $copies -eq 1 -and (Get-Service cryptsvc).Status -eq 'Running') -or ($code -eq 9 -and $copies -eq 0))
    $states = & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $desktop 'DesktopRepair.ps1') -Action Features | ConvertFrom-Json
    Confirm-That 'feature states are readable' ($states.build -gt 10000 -and $states.states.PSObject.Properties.Name -contains 'NetFx3')
} else { Write-Host 'Skipped outside GitHub Actions: elevated cleanup, startup switches and repairs.' }
if ($problems.Count) { throw ('Failed: ' + ($problems -join '; ')) }
Write-Host 'Maintenance checks passed.'

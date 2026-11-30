#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    if (($identity.Name -split '\\')[-1] -cne 'WDAGUtilityAccount') { throw 'Expected the Windows Sandbox guest.' }
} finally { $identity.Dispose() }

$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\Phase02Lab'
[IO.File]::WriteAllText((Join-Path $root 'marker.txt'),'BarqPhase02')
$results = 'C:\BarqLabResults'
$restored = Join-Path $results 'after-restart.json'
$path = Join-Path $results 'after-restored-sign-in.json'
if (![IO.File]::Exists($restored) -or [IO.File]::Exists($path)) { return }
$previous = [IO.File]::ReadAllText($restored) | ConvertFrom-Json
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
if ($boot -eq $previous.bootUtc) { return }
$evidence = @{stage='RestoredEntryLaunched'; bootUtc=$boot; restoredEntryObserved=$true}
$temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
[IO.File]::WriteAllText($temp,($evidence | ConvertTo-Json -Compress))
[IO.File]::Move($temp,$path)

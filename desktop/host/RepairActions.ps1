# Embedded in the desktop host and run elevated. Only the compiled operation name reaches it.
# Exit codes: 0 finished, 3 restart needed, 8 a service is switched off, 9 Windows is waiting for a restart.
$ErrorActionPreference='Stop'
$env:PSModulePath=Join-Path $PSHOME 'Modules'
$sys=[Environment]::SystemDirectory
$win=Split-Path $sys
# A service that someone switched off on purpose is reported, never switched back on.
function Assert-Enabled($names) { foreach ($name in $names) { if ((Get-Service -Name $name).StartType -eq 'Disabled') { exit 8 } } }
function Assert-Running($names) { foreach ($name in $names) { (Get-Service -Name $name).WaitForStatus('Running',[TimeSpan]::FromSeconds(20)) } }
function Invoke-Tool($name,[string[]]$arguments,[switch]$Optional) {
    & (Join-Path $sys $name) @arguments | Out-Null
    if ($LASTEXITCODE -and !$Optional) { throw ($name+' '+$LASTEXITCODE) }
}
try {
    switch ($op) {
        'NetRenew' {
            Invoke-Tool ipconfig.exe '/flushdns'
            # An adapter without a cable makes both commands return an error although the active one was renewed.
            Invoke-Tool ipconfig.exe '/release' -Optional
            Invoke-Tool ipconfig.exe '/renew' -Optional
        }
        'NetReset' {
            Invoke-Tool netsh.exe 'winsock','reset'
            # Windows returns an error for one protected key even when the rest was reset.
            Invoke-Tool netsh.exe 'int','ip','reset' -Optional
            exit 3
        }
        'Sound' {
            Assert-Enabled AudioEndpointBuilder,Audiosrv
            Restart-Service -Name AudioEndpointBuilder -Force
            Start-Service -Name Audiosrv
            Assert-Running AudioEndpointBuilder,Audiosrv
        }
        'Printer' {
            Assert-Enabled Spooler
            Stop-Service -Name Spooler -Force
            try {
                Get-ChildItem -LiteralPath (Join-Path $sys 'spool\PRINTERS') -File -Force |
                    Where-Object { $_.Extension -in '.spl','.shd' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
                    ForEach-Object { $_.Delete() }
            } finally { Start-Service -Name Spooler }
            Assert-Running Spooler
        }
        'UpdateReset' {
            Assert-Enabled wuauserv,BITS,cryptsvc
            if ((Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')) { exit 9 }
            $stamp='.barq-'+[DateTime]::Now.ToString('yyyyMMddHHmmss')
            $moved=@()
            $running=@(Get-Service wuauserv,BITS | Where-Object Status -eq Running | ForEach-Object Name)
            try {
                Stop-Service -Name BITS,wuauserv,cryptsvc -Force
                foreach ($folder in ($win+'\SoftwareDistribution'),($sys+'\catroot2')) {
                    if (![IO.Directory]::Exists($folder)) { continue }
                    # Any request can start the cryptographic service again within a moment.
                    for ($try=1;;$try++) {
                        try { [IO.Directory]::Move($folder,$folder+$stamp); break }
                        catch { if ($try -eq 5) { throw }; Stop-Service -Name BITS,wuauserv,cryptsvc -Force; Start-Sleep -Milliseconds 700 }
                    }
                    $moved+=$folder
                }
            } catch {
                foreach ($folder in $moved) { if (![IO.Directory]::Exists($folder)) { [IO.Directory]::Move($folder+$stamp,$folder) } }
                throw
            } finally { Start-Service -Name (@('cryptsvc')+$running) }
            Assert-Running cryptsvc
        }
        'Search' {
            Assert-Enabled WSearch
            Restart-Service -Name WSearch -Force
            Assert-Running WSearch
        }
        'Clock' {
            Assert-Enabled W32Time
            Start-Service -Name W32Time
            Assert-Running W32Time
            Invoke-Tool w32tm.exe '/resync','/rediscover'
        }
        default { throw 'Unknown operation' }
    }
    exit 0
} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }

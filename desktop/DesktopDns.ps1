#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('List','Inspect','Apply','Restore')][string]$Action='List',
    [guid]$Adapter,
    [ValidateSet('IPv4','IPv6')][string]$Family='IPv4',
    [ValidatePattern('^[0-9A-F]{64}$')][string]$Expected,
    [string]$Servers='auto'
)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\DnsRecovery'
$key="$Adapter-$Family"
$file=Join-Path $root "$key.json"

function Convert-Servers([string[]]$Values) {
    $kind=if ($Family -eq 'IPv4') {'InterNetwork'} else {'InterNetworkV6'}
    $seen=@{}
    foreach ($value in $Values) {
        $ip=[Net.IPAddress]::Parse($value)
        if ($ip.AddressFamily.ToString() -ne $kind -or $value.Contains('%') -or
            ($Family -eq 'IPv4' -and $value -cne $ip.ToString()) -or $seen.ContainsKey($ip.ToString())) { throw 'Invalid DNS address.' }
        $seen[$ip.ToString()]=$true
        $ip.ToString()
    }
}
function Read-Adapter {
    $found=@(Get-NetAdapter | Where-Object { [guid]$_.InterfaceGuid -eq $Adapter })
    if ($found.Count -ne 1) { throw 'Adapter unavailable.' }
    $found[0]
}
function Read-Dns {
    $nic=Read-Adapter
    $service=if ($Family -eq 'IPv4') {'Tcpip'} else {'Tcpip6'}
    $base="HKLM:\SYSTEM\CurrentControlSet\Services\$service\Parameters"
    $policy='HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient'
    foreach ($path in @($base,$policy)) {
        if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path).GetValue('NameServer')) { throw 'Managed DNS.' }
    }
    $interface=Get-Item -LiteralPath (Join-Path $base ('Interfaces\'+$Adapter.ToString('B')))
    $static=[string]$interface.GetValue('NameServer')
    $row=Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily $Family
    if (!$row) { throw 'DNS family unavailable.' }
    $effective=@($row.ServerAddresses | Where-Object { $_ })
    $config='auto'
    if ($static.Trim()) {
        $config=@(Convert-Servers ($static.Trim() -split '[,;\s]+')) -join ','
        if ($config -cne (@(Convert-Servers $effective) -join ',')) { throw 'DNS source is ambiguous.' }
    }
    [pscustomobject]@{config=$config; effective=$effective; index=$nic.ifIndex}
}
function Save-Record($Record) {
    $temp=Join-Path $root ([guid]::NewGuid().ToString()+'.tmp')
    [IO.File]::WriteAllText($temp,($Record | ConvertTo-Json -Compress))
    if ([IO.File]::Exists($file)) { [IO.File]::Replace($temp,$file,[System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($temp,$file) }
}
function Get-Token($State,$Record) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$key|$($State.config)|$($Record.original)|$($Record.last)|$($Record.pending)")))).Replace('-','') }
    finally { $sha.Dispose() }
}
function Set-DnsStep($State,[string]$Next,[bool]$Append) {
    $argsList=@('interface',$Family.ToLowerInvariant())
    if ($Append) {
        $addresses=$Next.Split(',')
        $argsList+=@('add','dnsservers',"name=$($State.index)","address=$($addresses[-1])","index=$($addresses.Count)",'validate=no')
    } elseif ($Next -eq 'auto') { $argsList+=@('set','dnsservers',"name=$($State.index)",'source=dhcp') }
    else { $argsList+=@('set','dnsservers',"name=$($State.index)",'source=static',"address=$Next",'validate=no') }
    $process=Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'netsh.exe') -ArgumentList $argsList -Verb RunAs -Wait -PassThru
    if ($process.ExitCode) { throw 'Windows rejected the DNS operation.' }
}
function Invoke-Dns {
    if ($Action -eq 'List') {
        $rows=@(Get-NetAdapter | ForEach-Object { @{id=([guid]$_.InterfaceGuid).ToString(); name=$_.Name} })
        return @{adapters=$rows}
    }
    if ($Adapter -eq [guid]::Empty) { throw 'Adapter required.' }
    $state=Read-Dns
    $record=if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw | ConvertFrom-Json }
    if ($record -and $record.key -cne $key) {throw 'Recovery identity mismatch.'}
    $conflict=$record -and $state.config -cne $record.last -and $state.config -cne $record.pending
    $token=Get-Token $state $record
    if ($Action -eq 'Inspect') {return @{config=$state.config;effective=$state.effective; token=$token; original=$record.original; conflict=[bool]$conflict}}
    if ($Action -eq 'Restore' -and !$Expected -and $record -and !$conflict) {
        if ((Read-Host "Restore $Adapter $Family from $($state.config) to $($record.original)? Type RESTORE") -cne 'RESTORE') {throw 'Cancelled.'}
        $Expected=$token
    }
    if ($conflict -or $Expected -cne $token) { throw 'Configuration changed. Read again.' }
    if ($Action -eq 'Restore') {
        if (!$record) {throw 'No recovery.'}
        $Servers=$record.original
    }
    if ($Servers -ne 'auto') {
        $Servers=@(Convert-Servers ($Servers.Split(','))) -join ','
        if (!$Servers) {throw 'Servers required.'}
    }
    if ($Servers -cne $state.config) {
        if (!$record) {
            $null=[IO.Directory]::CreateDirectory($root)
            $helper=Join-Path $root 'DesktopDns.ps1'
            if ($PSCommandPath -ine $helper) {Copy-Item -LiteralPath $PSCommandPath -Destination $helper -Force}
            $record=[pscustomobject]@{key=$key;original=$state.config;last=$state.config;pending=$null}
        }
        $parts=@($Servers.Split(','))
        for ($i=0;$i -lt $parts.Count;$i++) {
            $next=$parts[0..$i] -join ','
            $before=Read-Dns
            if ($before.config -cne $state.config) {throw 'External change.'}
            if ($next -ceq $state.config) {continue}
            $record.last=$state.config
            $record.pending=$next
            Save-Record $record
            Set-DnsStep $before $next ($i -gt 0)
            $state=Read-Dns
            if ($state.config -cne $next) {throw 'DNS verification failed.'}
            $record.last=$next
            $record.pending=$null
            Save-Record $record
        }
    }
    if ($Action -eq 'Restore') { [IO.File]::Delete($file) }
    return @{verified=$true}
}
$mutex=[Threading.Mutex]::new($false,"Local\BarqDns-$key")
try {
    try {$held=$mutex.WaitOne(0)} catch [Threading.AbandonedMutexException] {$held=$true}
    if (!$held) {throw 'DNS operation in progress.'}
    Invoke-Dns | ConvertTo-Json -Depth 5 -Compress
} finally { if ($held) {$mutex.ReleaseMutex()}; $mutex.Dispose() }

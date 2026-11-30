$ErrorActionPreference = 'Stop'
$entry = Join-Path (Split-Path $PSScriptRoot -Parent) 'EthernetSettings.ps1'
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('ethernet-' + [guid]::NewGuid().ToString('N')))).FullName
$testEntry = Join-Path $work 'EthernetSettings.ps1'
$handoffs = Join-Path $work 'Handoffs'
$body = [IO.File]::ReadAllText($entry)
$scope = '$root = Join-Path ([Environment]::GetFolderPath(''LocalApplicationData'')) ''Barq\EthernetHandoff'''
$marker = '$keywords = @{'
if (!$body.Contains($scope) -or !$body.Contains($marker)) { throw 'Cannot isolate Ethernet calls and handoff output.' }
$mock = @'
function Get-NetAdapter([switch]$Physical) {
    foreach ($index in 4,5) {
        [pscustomobject]@{Status='Up'; HardwareInterface=$true; InterfaceType=6
            InterfaceGuid="831fcc4e-b72b-41ee-992c-8d372e7b89e$index"
            DriverVersionString=$fixtureDriver; ifIndex=$index; Name="Ethernet $index"; InterfaceDescription="Fixture Adapter $index"}
    }
}
function Get-NetRoute([string]$PolicyStore) {
    [pscustomobject]@{DestinationPrefix='0.0.0.0/0'; InterfaceIndex=4}
    if ($fixtureVpn) { [pscustomobject]@{DestinationPrefix='0.0.0.0/1'; InterfaceIndex=7} }
}
function Get-NetAdapterAdvancedProperty([string]$InterfaceDescription) {
    if ($InterfaceDescription -ne 'Fixture Adapter 4') { return }
    [pscustomobject]@{RegistryKeyword='*EEE'; RegistryValue=@('1'); ValidRegistryValues=@('0','1')
        DisplayName='Fixture power setting'; ValidDisplayValues=@('Off (localized)','On (localized)')}
}
'@
$body = $body.Replace($scope,('$root = ''{0}''' -f $handoffs.Replace("'","''"))).Replace($marker,($mock + "`r`n" + $marker))
[IO.File]::WriteAllText($testEntry,$body)
$fixtureDriver = '1.2.3.4'
$fixtureVpn = $true
$state = & $testEntry -Id EthernetEee
if ($state.routeKnown -or $state.rows.Count -ne 1 -or $state.rows[0].property -cne '*EEE' -or
    (& $testEntry -Id EthernetGreen).rows.Count) { throw 'Expected ambiguous routes and only the advertised exact property.' }
$row = $state.rows[0]
$staged = & $testEntry -Id EthernetEee -Action Stage -Expected $row.token -Desired 0
if ($staged.status -cne 'EthernetHandoffSaved') { throw 'Explicit local handoff failed.' }
$handoff = [IO.File]::ReadAllText($staged.path) | ConvertFrom-Json
if ($handoff.status -cne 'ManualLocalHandoff' -or $handoff.interfaceGuid -cne $row.guid -or
    $handoff.original -cne '1' -or $handoff.desired -cne '0' -or (& $testEntry -Id EthernetEee).rows[0].current -cne '1') {
    throw 'Staged settings lost identity or changed adapter state.'
}
$fixtureDriver = '1.2.3.5'
$fixtureVpn = $false
if (!(& $testEntry -Id EthernetEee).routeKnown -or
    (& $testEntry -Id EthernetEee -Action Stage -Expected $row.token -Desired 0).status -cne 'TweakExternalChange' -or
    @(Get-ChildItem -LiteralPath $handoffs -Filter '*.json').Count -ne 1) {
    throw 'An intervening driver change did not invalidate the staged preview.'
}
[pscustomobject]@{fixture='Verified'; splitVpnAmbiguity=$true; unsupportedProperty=$true; driverDrift=$true; manualHandoff=$true}

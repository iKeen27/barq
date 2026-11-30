#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('EthernetEee','EthernetGreen','EthernetUltraLow','EthernetInterrupt')][string]$Id,
    [ValidateSet('Inspect','Stage')][string]$Action='Inspect',
    [string]$Expected,
    [string]$Desired
)
$ErrorActionPreference = 'Stop'
$keywords = @{
    EthernetEee=@('*EEE','EEELinkAdvertisement','AdvancedEEE')
    EthernetGreen=@('GreenEthernet','EnableGreenEthernet')
    EthernetUltraLow=@('ULPMode','UltraLowPowerMode')
    EthernetInterrupt=@('*InterruptModeration')
}

$eligible = @(Get-NetAdapter -Physical | Where-Object {
    $_.Status -eq 'Up' -and $_.HardwareInterface -and $_.InterfaceType -eq 6 -and
    $_.InterfaceGuid -and $_.DriverVersionString
})
$routes = @(Get-NetRoute -PolicyStore ActiveStore | Where-Object {
    $_.DestinationPrefix -in '0.0.0.0/0','::/0','0.0.0.0/1','128.0.0.0/1','::/1','8000::/1'
} | Select-Object -ExpandProperty InterfaceIndex -Unique)
$routeKnown = $routes.Count -eq 1 -and $routes[0] -in $eligible.ifIndex
if ($routeKnown) { $eligible = @($eligible | Where-Object ifIndex -EQ $routes[0]) }

$rows = @(foreach ($adapter in $eligible) {
    $properties = @(Get-NetAdapterAdvancedProperty -InterfaceDescription ([WildcardPattern]::Escape($adapter.InterfaceDescription)) |
        Where-Object RegistryKeyword -In $keywords[$Id])
    if ($properties.Count -ne 1) { continue }
    $property = $properties[0]
    $values = @($property.ValidRegistryValues)
    $labels = @($property.ValidDisplayValues)
    $current = @($property.RegistryValue)
    if ($current.Count -ne 1 -or $current[0] -notin $values -or $values.Count -lt 2 -or
        $values.Count -ne $labels.Count -or @($values | Sort-Object -Unique).Count -ne $values.Count) { continue }
    $options = @(for ($i = 0; $i -lt $values.Count; $i++) {
        [pscustomobject]@{value=[string]$values[$i]; label=[string]$labels[$i]}
    })
    $guid = ([guid]$adapter.InterfaceGuid).ToString()
    $identity = "$guid|$($adapter.DriverVersionString)|$($property.RegistryKeyword)|$($current[0])|$($values -join ',')"
    [pscustomobject]@{adapter=$adapter.Name; description=$adapter.InterfaceDescription; guid=$guid
        driver=$adapter.DriverVersionString; property=$property.RegistryKeyword; displayName=$property.DisplayName
        current=[string]$current[0]; values=$options; token=$identity}
})
if ($Action -eq 'Inspect') { return [pscustomobject]@{routeKnown=$routeKnown; rows=$rows} }

$selection = @($rows | Where-Object token -CEQ $Expected)
if ($selection.Count -ne 1 -or $Desired -ceq $selection[0].current -or $Desired -cnotin $selection[0].values.value) {
    return [pscustomobject]@{status='TweakExternalChange'}
}
$choice = $selection[0]
$record = [ordered]@{
    schema=1; status='ManualLocalHandoff'; id=$Id
    adapter=$choice.adapter; description=$choice.description; interfaceGuid=$choice.guid; driverVersion=$choice.driver
    keyword=$choice.property; property=$choice.displayName; original=$choice.current; desired=$Desired
    originalLabel=($choice.values | Where-Object value -CEQ $choice.current).label
    desiredLabel=($choice.values | Where-Object value -CEQ $Desired).label
    instructions='Local console only. Recheck adapter GUID, driver version, keyword and original value before changing anything. Recover by selecting the original value only if the applied value is still present.'
}
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\EthernetHandoff'
$null = [IO.Directory]::CreateDirectory($root)
$file = Join-Path $root "$Id-$([guid]::NewGuid().ToString('N')).json"
[IO.File]::WriteAllText($file,($record | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
[pscustomobject]@{status='EthernetHandoffSaved'; path=$file}

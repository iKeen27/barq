#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$scriptPath = Join-Path $package 'XboxServices.ps1'
$body = [IO.File]::ReadAllText($scriptPath)
$start = $body.IndexOf('function Get-XboxServiceConfiguration')
$end = $body.IndexOf('$policyReadable = $true')
if ($start -lt 0 -or $end -le $start) { throw 'Cannot isolate the Xbox service probes.' }
$probes = @'
function Get-XboxServiceConfiguration([string]$Name) {
    if ($Name -eq 'XboxNetApiSvc') { throw 'Fixture configuration unavailable.' }
    [pscustomobject]@{
        Present = $Name -in 'XboxGipSvc','GamingServices','GamingServicesNet'
        Missing = $Name -eq 'XblGameSave'
        Delayed = $Name -eq 'GamingServices'
        StartTriggers = $(if ($Name -eq 'XboxGipSvc') { 1 })
        StopTriggers = $(if ($Name -eq 'XboxGipSvc') { 0 })
    }
}
function Get-XboxServiceObservedPolicy {
    if ($denyPolicy) { throw 'Fixture policy access denied.' }
    [pscustomobject]@{Service='XboxGipSvc'; StartupMode=4; precedence=2}
    [pscustomobject]@{Service='XboxGipSvc'; StartupMode=3; precedence=1}
    [pscustomobject]@{Service='GamingServices'; StartupMode=4; precedence=1}
    [pscustomobject]@{Service='GamingServices'; StartupMode=2; precedence=1}
}
function Get-Service {
    [CmdletBinding()]
    param([string]$Name)
    if ($Name -eq 'XblGameSave') { throw 'Known absent service should not reach this probe.' }
    if ($Name -notin 'XboxGipSvc','GamingServices') { throw 'Fixture service access unavailable.' }
    $manual = $Name -eq 'XboxGipSvc'
    $result = [pscustomobject]@{
        Status = $(if ($manual) { 'Stopped' } else { 'Running' })
        StartType = $(if ($manual) { 'Manual' } else { 'Automatic' })
        ServicesDependedOn = @(if ($manual) { [pscustomobject]@{ServiceName='ExampleDependency'} })
        DependentServices = @()
    }
    $result | Add-Member -MemberType ScriptMethod -Name Dispose -Value {}
    $result
}
'@
$simulate = [scriptblock]::Create($body.Substring(0,$start) + $probes + [Environment]::NewLine + $body.Substring($end))
$denyPolicy = $false
$rows = (& $simulate).services
if (($rows.name -join ',') -cne 'XboxGipSvc,XblAuthManager,XblGameSave,XboxNetApiSvc,GamingServices,GamingServicesNet') {
    throw 'Unexpected Xbox service inventory.'
}
$accessories = $rows[0]
$gaming = $rows[4]
if ($accessories.presence -ne 'Observed' -or $accessories.runtime -ne 'Stopped' -or $accessories.startMode -ne 'Manual' -or
    $accessories.delayed -ne 'NotApplicable' -or $accessories.startTriggers -ne 1 -or $accessories.stopTriggers -ne 0 -or
    ($accessories.requires -join ',') -ne 'ExampleDependency' -or $null -eq $accessories.dependents -or $accessories.dependents.Count -ne 0 -or
    $accessories.groupPolicy -ne 'Observed' -or $accessories.policyMode -ne 'Manual') { throw 'Incorrect manual service report.' }
if ($rows[2].presence -ne 'Missing' -or $rows[1].presence -ne 'Unknown' -or $rows[3].presence -ne 'Unknown' -or
    $rows[5].presence -ne 'Observed' -or $rows[5].runtime -ne 'Unknown' -or $null -ne $rows[5].requires -or
    $rows[5].groupPolicy -ne 'NotObserved') { throw 'Service presence and access outcomes were conflated.' }
if ($gaming.runtime -ne 'Running' -or $gaming.startMode -ne 'Automatic' -or $gaming.delayed -ne 'Yes' -or
    $null -ne $gaming.startTriggers -or $gaming.groupPolicy -ne 'Unknown') { throw 'Incorrect automatic service report.' }
$denyPolicy = $true
$rows = (& $simulate).services
if (@($rows | Where-Object groupPolicy -NE 'Unknown').Count -or $rows[0].startMode -ne 'Manual') {
    throw 'Denied policy access affected the observed service start mode.'
}
[pscustomobject]@{fixture='Verified'; services=$rows.Count; nativeProbe=$false}

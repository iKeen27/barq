#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$catalog = [ordered]@{
    XboxGipSvc='XboxSvcAccessories'
    XblAuthManager='XboxSvcAuth'
    XblGameSave='XboxSvcSaves'
    XboxNetApiSvc='XboxSvcNetwork'
    GamingServices='XboxSvcGaming'
    GamingServicesNet='XboxSvcGaming'
}

function Get-XboxServiceConfiguration([string]$Name) {
    if (!('Barq.ServiceInspect' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'lib\Barq.ServiceInspectNative.cs')
    }
    [Barq.ServiceInspect]::ReadConfiguration($Name)
}

function Get-XboxServiceObservedPolicy {
    Get-CimInstance -Namespace 'root\RSOP\Computer' -ClassName RSOP_SystemService -OperationTimeoutSec 4 |
        Select-Object Service,StartupMode,precedence
}

$policyReadable = $true
$policies = @()
try { $policies = @(Get-XboxServiceObservedPolicy) } catch { $policyReadable = $false }
$startNames = @{2='Automatic';3='Manual';4='Disabled'}
$services = @(foreach ($name in $catalog.Keys) {
    $entry = [ordered]@{name=$name; feature=$catalog[$name]; presence='Unknown'; runtime='Unknown'; startMode='Unknown'
        delayed='Unknown'; startTriggers=$null; stopTriggers=$null; requires=$null; dependents=$null; groupPolicy='Unknown'; policyMode='Unknown'}
    $config = try { Get-XboxServiceConfiguration $name } catch { $null }
    if ($config -and $config.Missing) {
        $entry.presence = 'Missing'
    } else {
        if ($config -and $config.Present) { $entry.presence = 'Observed' }
        $service = try { Get-Service -Name $name -ErrorAction Stop } catch { $null }
        if ($service) {
            $entry.presence = 'Observed'
            try {
                try {
                    $state = [string]$service.Status
                    if ($state) { $entry.runtime = $state }
                } catch {}
                try {
                    $mode = [string]$service.StartType
                    if ($mode) { $entry.startMode = $mode }
                } catch {}
                try { $entry.requires = @($service.ServicesDependedOn | ForEach-Object ServiceName | Sort-Object) } catch {}
                try { $entry.dependents = @($service.DependentServices | ForEach-Object ServiceName | Sort-Object) } catch {}
            } finally { $service.Dispose() }
        }
        if ($config) {
            $entry.startTriggers = $config.StartTriggers
            $entry.stopTriggers = $config.StopTriggers
            if ($entry.startMode -eq 'Automatic' -and $null -ne $config.Delayed) {
                $entry.delayed = if ($config.Delayed) {'Yes'} else {'No'}
            }
        }
        if ($entry.startMode -in 'Manual','Disabled','Boot','System') { $entry.delayed = 'NotApplicable' }
    }
    if ($policyReadable) {
        $policy = @($policies | Where-Object Service -EQ $name | Sort-Object precedence)
        if (!$policy.Count) { $entry.groupPolicy = 'NotObserved' }
        elseif ($startNames.ContainsKey([int]$policy[0].StartupMode) -and
            @($policy | Where-Object precedence -EQ $policy[0].precedence | Select-Object -ExpandProperty StartupMode -Unique).Count -eq 1) {
            $entry.groupPolicy = 'Observed'
            $entry.policyMode = $startNames[[int]$policy[0].StartupMode]
        }
    }
    [pscustomobject]$entry
})
[pscustomobject]@{services=$services}

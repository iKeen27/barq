$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$root = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('power-standard-' + [guid]::NewGuid().ToString('N')))).FullName
$package = [IO.Directory]::CreateDirectory((Join-Path $root 'Extracted')).FullName
$lib = [IO.Directory]::CreateDirectory((Join-Path $package 'lib')).FullName
$recovery = Join-Path $root 'Recovery'
$state = Join-Path $root 'active.txt'
$restrict = Join-Path $root 'restricted.txt'
$shim = Join-Path $root 'FixturePowerCfg.ps1'
$active = Join-Path $package 'PowerPlan.ps1'
$saved = Join-Path $recovery 'PowerPlan.ps1'
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$original = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
$other = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$source = [IO.File]::ReadAllText((Join-Path $project 'PowerPlan.ps1'))
$scopePower = '$powercfg = Join-Path ([Environment]::SystemDirectory) ''powercfg.exe'''
$scopeRoot = '$root = Join-Path ([Environment]::GetFolderPath(''LocalApplicationData'')) ''Barq\PowerPlanRecovery'''
if (!$source.Contains($scopePower) -or !$source.Contains($scopeRoot)) { throw 'The test cannot isolate powercfg.' }
$source = $source.Replace($scopePower,('$powercfg = ''{0}''' -f $shim.Replace("'","''"))).Replace($scopeRoot,('$root = ''{0}''' -f $recovery.Replace("'","''")))
$policyStart = $source.IndexOf('function Test-PowerPlanAccess(')
$policyEnd = if ($policyStart -ge 0) { $source.IndexOf('$approved = $false',$policyStart) } else { -1 }
if ($policyEnd -le $policyStart) { throw 'The test cannot isolate the system power policy probe.' }
$policyProbe = 'function Test-PowerPlanAccess([string[]]$Plans) {{ ![IO.File]::Exists(''{0}'') }}' -f $restrict.Replace("'","''")
$source = $source.Substring(0,$policyStart) + $policyProbe + [Environment]::NewLine + $source.Substring($policyEnd)
# The isolated copy also runs on Windows Server build machines. The shipped script keeps its Windows 11 gate.
$source = $source.Replace('Get-ItemPropertyValue -LiteralPath ''HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions'' -Name ProductType','''WinNT''')
[IO.File]::WriteAllText($active,$source)
[IO.File]::WriteAllText($state,$original)
[IO.File]::WriteAllText($shim,(@'
param($Command,$Plan)
$global:LASTEXITCODE = 0
switch ($Command) {
    '/list' {
        'Power Scheme GUID: @balanced@ (Balanced)'
        'Power Scheme GUID: @original@ (Original)'
        'Power Scheme GUID: @other@ (Other)'
    }
    '/setactive' { [IO.File]::WriteAllText('@state@',$Plan) }
    default { throw 'Unexpected fixture command.' }
}
'@).Replace('@balanced@',$balanced).Replace('@original@',$original).Replace('@other@',$other).Replace('@state@',$state))
[IO.File]::WriteAllText((Join-Path $lib 'Barq.Inspect.psm1'),(@'
function ConvertFrom-BarqPowerPlan([string]$Output) {
    [regex]::Match($Output,'[0-9a-f-]{36}').Value
}
function Get-BarqPowerPlan {
    @{powerPlan=[IO.File]::ReadAllText('@state@'); status='Observed'}
}
Export-ModuleMember -Function ConvertFrom-BarqPowerPlan,Get-BarqPowerPlan
'@).Replace('@state@',$state))
[IO.File]::Copy((Join-Path $project 'lib\Barq.Common.psm1'),(Join-Path $lib 'Barq.Common.psm1'))
[IO.File]::WriteAllText($restrict,'blocked')
if ((& $active).canApply -or (& $active -Action ApplyBalanced -Expected $original -Confirm:$false).status -cne 'PowerPlanRestricted') {
    throw 'Simulated policy restriction did not block applying the power plan.'
}
[IO.File]::Move($restrict,(Join-Path $root 'restriction tested.txt'))
if (!(& $active).canApply -or (& $active -Action ApplyBalanced -Expected $other -Confirm:$false).status -cne 'PowerPlanChanged' -or
    [IO.File]::ReadAllText($state) -cne $original) { throw 'The stale preview was accepted.' }
if ((& $active -Action ApplyBalanced -Expected $original -Confirm:$false).status -cne 'PowerPlanApplied' -or
    [IO.File]::ReadAllText($state) -cne $balanced -or !(& $active).canRestore) { throw 'Balanced activation was not verified.' }
Remove-Module Barq.Inspect
[IO.Directory]::Move($package,(Join-Path $root 'Moved extracted package'))
[IO.File]::WriteAllText($state,$other)
if ((& $saved -Action Restore -Confirm:$false).status -cne 'PowerPlanChanged' -or [IO.File]::ReadAllText($state) -cne $other) {
    throw 'Restore overwrote a different plan.'
}
[IO.File]::WriteAllText($state,$balanced)
if ((& $saved -Action Restore -Confirm:$false).status -cne 'PowerPlanRestored' -or [IO.File]::ReadAllText($state) -cne $original) {
    throw 'Independent restore did not return the original GUID.'
}
if ('HighPerformance' -cnotin (& $saved).choices -or
    (& $saved -Action Apply -Expected $original -Desired HighPerformance -Confirm:$false).status -cne 'PowerPlanApplied' -or
    [IO.File]::ReadAllText($state) -cne $other -or
    (& $saved -Action Restore -Confirm:$false).status -cne 'PowerPlanRestored' -or [IO.File]::ReadAllText($state) -cne $original) {
    throw 'High Performance did not restore the exact original plan.'
}
[IO.File]::WriteAllText($state,$balanced)
if ('UltimatePerformance' -cnotin (& $saved).choices -or
    (& $saved -Action Apply -Expected $balanced -Desired UltimatePerformance -Confirm:$false).status -cne 'PowerPlanApplied' -or
    [IO.File]::ReadAllText($state) -cne $original -or
    (& $saved -Action Restore -Confirm:$false).status -cne 'PowerPlanRestored' -or [IO.File]::ReadAllText($state) -cne $balanced) {
    throw 'Ultimate Performance did not restore the exact original plan.'
}
[pscustomobject]@{simulatedPowercfg='Verified'; policyBlock='Verified'; stalePreview='Verified'; installedTargets='Verified'
    independentRestore='Verified'; liveWrite=$false}

#requires -Version 5.1
# Compile only the orchestration and comparison functions. No real file or service operations.
$ErrorActionPreference='Stop'
$sys='C:\Fixture\System32'
$root=Split-Path $PSScriptRoot -Parent
$source=Get-Content "$root\desktop\host\SystemActions.ps1" -Raw -Encoding UTF8
$tokens=$null;$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$errors)
if ($errors.Count) { throw 'Invalid source' }
foreach ($fn in 'Invoke-UpdateMaintenance','Read-UpdateServices','Assert-CacheMatch') {
    $node=$tree.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn},$true)
    $commands=$node.FindAll({param($n) $n -is [Management.Automation.Language.CommandAst]},$true)
    foreach ($command in $commands) {
        if ($command.GetCommandName() -notin 'Get-Service','Start-Service','Stop-Service','Read-UpdateServices',
            'Read-CacheInventory','Confirm-Change','Remove-ReviewedCacheFile','Assert-CacheMatch','Join-Path',
            'Where-Object','ForEach-Object') { throw 'Unexpected command in simulated branch' }
    }
    $body=$node.Extent.Text -replace '(Get|Start|Stop)-Service','$1-FixtureService' -replace 'exit 4',"throw 'Unchanged'"
    . ([scriptblock]::Create($body))
}
function Reset-Fixture {
    $script:fixture=@{calls=@();inventory=0;summary='';items=@{first=@{size=15;written=1;created=2};second=@{size=55;written=3;created=4}}}
    foreach ($id in 'wuauserv','BITS') {
        $fixture[$id]=[pscustomobject]@{Status='Running';StartType='Manual';CanStop=$true;DependentServices=@()}
        $fixture[$id] | Add-Member ScriptMethod Refresh {}
    }
    $script:mutation={}
}
function Get-FixtureService($Name,$ErrorAction) { foreach ($id in $Name) { $fixture[$id] } }
function Stop-FixtureService($Name,$ErrorAction) {
    $fixture.calls+='stop-'+$Name
    if ($fixture.stopFail -eq $Name) { throw 'Stop failure' }
    $fixture[$Name].Status='Stopped'
}
function Start-FixtureService($Name,$ErrorAction) {
    $fixture.calls+='start-'+$Name
    if ($fixture.startFail -eq $Name) { throw 'Start failure' }
    $fixture[$Name].Status='Running'
}
function Confirm-Change($summary) { $fixture.summary=$summary; & $mutation }
function Read-CacheInventory($folder) {
    $fixture.inventory++
    $result=@{}
    foreach ($key in $fixture.items.Keys) { $result[$key]=$fixture.items[$key].Clone() }
    $result
}
function Remove-ReviewedCacheFile($path,$before) {
    if ($fixture.locked) { throw 'Locked' }
    $fixture.items.Remove($path)
    if ($fixture.resume) { $fixture.BITS.Status='Running' }
}
function Expect-Error($mode,$message) {
    try { Invoke-UpdateMaintenance $mode } catch { if ($_.Exception.Message -notlike $message) { throw }; return }
    throw ('Expected '+$message)
}
function Assert-Calls($expected) {
    if (($fixture.calls -join ',') -cne $expected) { throw ('Unexpected calls: '+($fixture.calls -join ',')) }
}
Reset-Fixture
Invoke-UpdateMaintenance Cache
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv,start-BITS'
if ($fixture.items.Count -or $fixture.summary -notlike '*2 files, 70 bytes*') { throw 'Preview mismatch' }
Reset-Fixture
$fixture.BITS.Status='Stopped'
Invoke-UpdateMaintenance UpdateRepair
Assert-Calls 'stop-wuauserv,start-wuauserv'
Reset-Fixture
$mutation={ $fixture.BITS.Status='Stopped' }
Expect-Error Cache 'Update service changed'
Assert-Calls ''
Reset-Fixture
$mutation={ $fixture.items.second.written++ }
Expect-Error Cache 'Cache changed'
if ($fixture.items.Count -ne 2) { throw 'Stale deletion' }
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv,start-BITS'
Reset-Fixture
$fixture.resume=$true
Expect-Error Cache 'Downloads active'
if ($fixture.items.Count -ne 1 -or $script:cleared -ne 1) { throw 'Partial count mismatch' }
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv'
Reset-Fixture
$fixture.locked=$true
Expect-Error Cache 'Locked'
if ($script:cleared -ne 0) { throw 'Stale removal count' }
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv,start-BITS'
Reset-Fixture
$fixture.stopFail='BITS'
Expect-Error UpdateRepair 'Stop failure'
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv'
Reset-Fixture
$fixture.startFail='wuauserv'
Expect-Error UpdateRepair 'Service restart incomplete: wuauserv'
Assert-Calls 'stop-wuauserv,stop-BITS,start-wuauserv,start-BITS'
Reset-Fixture
$fixture.BITS.DependentServices=@([pscustomobject]@{Status='Running'})
Expect-Error Cache 'Update service busy*'
Assert-Calls ''
Reset-Fixture
$fixture.items.Clear()
Expect-Error Cache 'Unchanged'
Assert-Calls ''
'PASS: simulated cache preview, stale inventory, idle services, active dependencies, locked files and independent restart attempts.'

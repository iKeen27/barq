#requires -Version 5.1
# Only synthetic task, capability and recovery objects enter these checks.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$source=Get-Content "$root\desktop\host\SystemActions.ps1" -Raw -Encoding UTF8
$tokens=$null;$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$errors)
if ($errors.Count) { throw 'Parse failure' }
foreach ($fn in 'Confirm-CurrentRecord','Read-SshState','Read-DailyTask') {
    $node=$tree.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn},$true)
    . ([scriptblock]::Create($node.Extent.Text))
}
function Get-FixtureBranch($label) {
    $node=$tree.Find({param($n) $n -is [Management.Automation.Language.StatementBlockAst] -and
        $n.Parent -is [Management.Automation.Language.SwitchStatementAst] -and $n.Extent.Text.Replace(([char]13).ToString(),[string]::Empty).TrimStart().StartsWith($label)},$true)
    if (!$node) { throw 'Missing operation' }
    [scriptblock]::Create(($node.Extent.Text.Trim().Substring(1,$node.Extent.Text.Trim().Length-2) -replace 'exit 5',"throw 'Needs review'"))
}
$daily=Get-FixtureBranch ('{'+[Environment]::NewLine+'            $name=''Barq Registry Backup''' -replace '\r','')
$ssh=Get-FixtureBranch ('{'+[Environment]::NewLine+'            $cap=''OpenSSH.Server' -replace '\r','')
$sys='C:\Fixture'
$fixture=@{}
function Snapshot($name) { $fixture.record | ConvertTo-Json | ConvertFrom-Json }
function Finish-Restore($name) { $fixture.archived=$true }
function Confirm-Change($summary) { & $mutation }
function Get-ScheduledTask($TaskPath,$ErrorAction) { $fixture.task }
function Export-ScheduledTask($TaskName,$TaskPath,$ErrorAction) { $fixture.xml }
function Unregister-ScheduledTask($TaskPath,$TaskName,$Confirm) { $fixture.task=$null; $fixture.removed=$true }
function Read-Number($path,$name) { $fixture.number }
function Set-Number($path,$name,$value) { $fixture.number=$value }
function Get-Service($ErrorAction) { $fixture.svc }
function Get-NetFirewallRule($ErrorAction) { $fixture.rule }
function Get-WindowsCapability([switch]$Online,$Name,$ErrorAction) { @{State=$fixture.cap} }
function Remove-WindowsCapability([switch]$Online,$Name) {
    $fixture.removed=$true
    $fixture.cap='NotPresent'
    $fixture.svc=$null
    if (!$fixture.keepRule) { $fixture.rule=$null }
    @{RestartNeeded=$false}
}
function Expect-Block($action,$message) {
    try { & $action } catch {
        if ($_.Exception.Message -ne $message -or $fixture.archived -or $fixture.removed) { throw }
        return
    }
    throw 'Expected conflict'
}
$op='DailyRestore'
$fixture.record=@{task='Barq Registry Backup';before='absent'}
$fixture.number='1'
$fixture.xml='original'
$fixture.task=[pscustomobject]@{
    TaskName='Barq Registry Backup'; Description='Barq daily registry backup'
    Principal=@{UserId='SYSTEM'}; Settings=@{Enabled=$true}
    Actions=@(@{Execute='C:\Fixture\schtasks.exe';Arguments='/Run /TN \Microsoft\Windows\Registry\RegIdleBackup'})
    Triggers=@(@{Enabled=$true;DaysInterval=1;StartBoundary='2026-12-13T00:30:00'})
}
$mutation={ $fixture.xml='replacement' }
Expect-Block $daily 'Daily backup conflict'
$mutation={ $fixture.task.Principal.UserId='other' }
Expect-Block $daily 'Task changed'
$fixture.task.Principal.UserId='SYSTEM'
$mutation={ $fixture.number='0' }
Expect-Block $daily 'Daily backup conflict'
$fixture.number='1'
$mutation={}
& $daily
if (!$fixture.archived -or !$fixture.removed -or $fixture.number -ne 'absent') { throw 'Daily restore failed' }
$op='SshRestore'
function Reset-SshFixture {
    $fixture.Clear()
    $fixture.record=@{before='NotPresent';after='Installed'}
    $fixture.cap='Installed'
    $fixture.svc=[pscustomobject]@{Name='sshd';StartType='Automatic';Status='Running'}
    $fixture.rule=[pscustomobject]@{Name='OpenSSH-Server-In-TCP';Enabled='True';Profile='Private';Action='Allow'}
}
Reset-SshFixture
$mutation={ $fixture.rule.Profile='Public' }
Expect-Block $ssh 'SSH configuration changed'
$mutation={ $fixture.svc.StartType='Manual' }
Expect-Block $ssh 'SSH configuration changed'
$mutation={}
Expect-Block $ssh 'Needs review'
Reset-SshFixture
$mutation={ $fixture.record.after='other' }
Expect-Block $ssh 'Recovery record changed'
Reset-SshFixture
$mutation={}
$fixture.keepRule=$true
try { & $ssh; throw 'Expected remaining rule' } catch { if ($_.Exception.Message -ne 'Needs review' -or $fixture.archived) { throw } }
Reset-SshFixture
& $ssh
if (!$fixture.archived -or !$fixture.removed) { throw 'SSH restore failed' }
'PASS: simulated task replacement, identity and value conflicts, SSH service, firewall, partial recovery and clean restores.'

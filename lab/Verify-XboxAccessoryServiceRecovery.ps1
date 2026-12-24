#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$runnerPath = Join-Path $PSScriptRoot 'XboxAccessoryServiceQualification.ps1'
$tokens = $null
$parseErrors = $null
$runner = [System.Management.Automation.Language.Parser]::ParseFile($runnerPath,[ref]$tokens,[ref]$parseErrors)
if ($parseErrors) { throw 'Cannot parse the Xbox lab runner.' }
$statements = $runner.EndBlock.Statements
$readRecovery = @($statements | Where-Object {
    $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq 'Read-LabRecovery'
})
$bodyStart = @($statements | Where-Object { $_.Extent.Text.StartsWith('if ($Action -eq ''Preview'') {') })
if ($readRecovery.Count -ne 1 -or $bodyStart.Count -ne 1) { throw 'Cannot isolate the Xbox lab recovery flow.' }

$fixtureRoot = [IO.Directory]::CreateDirectory((Join-Path $OutputDirectory ('XboxLabFixture-' + [guid]::NewGuid().ToString('N')))).FullName
$activeBackup = Join-Path $fixtureRoot 'Original.json'
[IO.File]::WriteAllBytes((Join-Path $fixtureRoot 'Operation.lock'),[byte[]]@())
$fixture = @{runtime='Running'; digest=('A' * 64); dependencyReady=$true; dependentRunning=$false
    mode='Normal'; boot='fixture-boot'; writes=0}
$adapters = @'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$root = $fixtureRoot
$backup = $activeBackup
$boot = $fixture.boot
$machine = 'fixture-machine'
$serviceName = 'XboxGipSvc'
$version = @{CurrentBuild=26100}
$activeStates = 'Running','Stopped'

function Assert-ProtectedLabPath([string]$Path) {
    if ([IO.Path]::GetDirectoryName($Path) -cne $fixtureRoot -or ![IO.File]::Exists($Path)) {
        throw 'Unexpected fixture file path.'
    }
}
function Set-LabRecoveryOwner([string]$Path) { Assert-ProtectedLabPath $Path }
function Get-LabServiceState {
    $runtime = $fixture.runtime
    [pscustomobject]@{
        digest=$fixture.digest; runtime=$runtime; startMode='Manual'
        token="$($fixture.digest):$runtime"
        canStart=($runtime -ceq 'Stopped' -and $fixture.dependencyReady)
        canStop=($runtime -ceq 'Running' -and !$fixture.dependentRunning)
    }
}
function Set-LabRuntime([string]$State) {
    if (![IO.File]::Exists($backup)) { throw 'Transition attempted without durable recovery.' }
    if ($fixture.mode -eq 'Denied') { throw [UnauthorizedAccessException]::new('Fixture operation denied.') }
    $fixture.writes++
    $fixture.runtime = $State
    if ($fixture.mode -eq 'Interrupted') { throw 'Fixture interrupted after the transition.' }
}
'@
$operationalFlow = @($statements | Where-Object { $_.Extent.StartOffset -ge $bodyStart[0].Extent.StartOffset })
$flow = ($operationalFlow | ForEach-Object { $_.Extent.Text }) -join [Environment]::NewLine
$attributes = @($runner.ParamBlock.Attributes | ForEach-Object { $_.Extent.Text })
$scriptParts = $attributes + @($runner.ParamBlock.Extent.Text,$adapters,$readRecovery[0].Extent.Text,$flow)
$simulate = [scriptblock]::Create(($scriptParts -join [Environment]::NewLine))
$allowedCommands = 'Set-StrictMode','Join-Path','Get-Item','ConvertFrom-Json','ConvertTo-Json',
    'Assert-ProtectedLabPath','Set-LabRecoveryOwner','Read-LabRecovery','Get-LabServiceState','Set-LabRuntime'
$unexpected = $simulate.Ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -cnotin $allowedCommands
},$true)
if ($unexpected) { throw "Unexpected command in the simulated recovery flow: $($unexpected.Extent.Text)" }

function Assert-Failure([scriptblock]$Operation,[string]$Text) {
    try { $null = & $Operation }
    catch {
        if (!$_.Exception.Message.Contains($Text)) { throw }
        return
    }
    throw "Expected rejection containing: $Text"
}

$running = (& $simulate).observation.token
& $simulate -Action Stop -Expected $running -WhatIf
if ($fixture.writes -or [IO.File]::Exists($activeBackup)) { throw 'WhatIf changed the fixture.' }
$fixture.dependentRunning = $true
Assert-Failure { & $simulate -Action Stop -Expected $running -Confirm:$false } 'would affect a service dependency'
$fixture.dependentRunning = $false
$fixture.digest = 'B' * 64
Assert-Failure { & $simulate -Action Stop -Expected $running -Confirm:$false } 'changed after preview'
if ($fixture.writes -or [IO.File]::Exists($activeBackup)) { throw 'Rejected operations changed the fixture.' }

$running = (& $simulate).observation.token
$fixture.mode = 'Denied'
Assert-Failure { & $simulate -Action Stop -Expected $running -Confirm:$false } 'Fixture operation denied'
if ((& $simulate).recovery.original -cne 'Running' -or $fixture.writes) { throw 'Denied operation lost the original state.' }
$null = & $simulate -Action Restore -Expected $running -Confirm:$false
if ([IO.File]::Exists($activeBackup) -or $fixture.writes) { throw 'Restore should retire an unapplied record without a write.' }

$fixture.mode = 'Interrupted'
Assert-Failure { & $simulate -Action Stop -Expected $running -Confirm:$false } 'Fixture interrupted'
if ($fixture.runtime -cne 'Stopped' -or $fixture.writes -ne 1) { throw 'Expected an interrupted transition.' }
$fixture.mode = 'Normal'
$fixture.boot = 'different-boot'
Assert-Failure { & $simulate } 'does not match this service, machine or Windows session'
$fixture.boot = 'fixture-boot'
$fixture.digest = 'C' * 64
$stopped = (& $simulate).observation.token
Assert-Failure { & $simulate -Action Restore -Expected $stopped -Confirm:$false } 'conflicts with the saved session'
if (![IO.File]::Exists($activeBackup) -or $fixture.writes -ne 1) { throw 'A conflict removed or overwrote recovery.' }
$fixture.digest = 'B' * 64
$stopped = (& $simulate).observation.token
$restored = & $simulate -Action Restore -Expected $stopped -Confirm:$false
if ($restored.runtime -cne 'Running' -or [IO.File]::Exists($activeBackup)) { throw 'Restore did not recover the running state.' }

$fixture.runtime = 'Stopped'
$fixture.dependencyReady = $false
Assert-Failure { & $simulate -Action Start -Expected $stopped -Confirm:$false } 'would affect a service dependency'
$fixture.dependencyReady = $true
$started = & $simulate -Action Start -Expected $stopped -Confirm:$false
$running = (& $simulate).observation.token
$restored = & $simulate -Action Restore -Expected $running -Confirm:$false
if ($started.runtime -cne 'Running' -or $restored.runtime -cne 'Stopped' -or
    $fixture.writes -ne 4 -or [IO.File]::Exists($activeBackup)) { throw 'Start and Restore did not preserve the stopped original.' }

[pscustomobject]@{fixture='Verified'; nativeServiceCalls=$false; simulatedTransitions=$fixture.writes}

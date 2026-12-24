#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$tokens = $null
$errors = $null
$guard = [System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $PSScriptRoot 'ExplorerOptionsQualification.ps1'),[ref]$tokens,[ref]$errors)
if ($errors) { throw 'Cannot parse the Explorer qualification guard.' }
$selector = @($guard.EndBlock.Statements | Where-Object {
    $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq 'Get-BarqExplorerOptionsQualification'
})
if ($selector.Count -ne 1) { throw 'Cannot isolate the Explorer qualification selector.' }
$simulate = $selector[0].Body.GetScriptBlock()

function Get-BarqStartupAppGuest([switch]$HyperVGuest) {
    if (!$HyperVGuest -or !$scenario.guest) { throw 'Fixture rejected the guest.' }
}
function Get-ItemProperty {
    [CmdletBinding()]
    param([string]$LiteralPath)
    if ($LiteralPath -cne 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') { throw 'Unexpected fixture path.' }
    [pscustomobject]@{EditionID=$scenario.edition; CurrentBuild=$scenario.build}
}
function Get-NetAdapter {
    [CmdletBinding()]
    param()
    [pscustomobject]@{Status=$scenario.network}
}

$scenarios = @(
    @{guest=$true; edition='Core'; build='26100'; network='Disabled'; expected='Extensions'}
    @{guest=$true; edition='Professional'; build='26100'; network='Disabled'; expected='Extensions'}
    @{guest=$true; edition='Core'; build='26200'; network='Disabled'; expected='Extensions'}
    @{guest=$true; edition='Professional'; build='26200'; network='Disabled'; expected='Extensions'}
    @{guest=$true; edition='Professional'; build='26300'; network='Disabled'; expected='Extensions,HiddenItems,TaskbarAlignment,TaskView'}
    @{guest=$true; edition='Core'; build='26300'; network='Disabled'; expected=''; error='outside the File Explorer lab scope'}
    @{guest=$true; edition='Professional'; build='26000'; network='Disabled'; expected=''; error='outside the File Explorer lab scope'}
    @{guest=$true; edition='Professional'; build='26200'; network='Up'; expected=''; error='requires an offline Hyper-V guest'}
    @{guest=$false; edition='Professional'; build='26100'; network='Disabled'; expected=''; error='Fixture rejected the guest'}
)
foreach ($scenario in $scenarios) {
    $actual = ''
    $message = ''
    try { $actual = (& $simulate) -join ',' } catch { $message = $_.Exception.Message }
    if ($actual -cne $scenario.expected -or
        ($scenario.ContainsKey('error') -and !$message.Contains($scenario.error)) -or
        (!$scenario.ContainsKey('error') -and $message)) {
        throw "Unexpected Explorer scope for $($scenario.edition) build $($scenario.build): $actual $message"
    }
}
[pscustomobject]@{fixture='Verified'; scenarios=$scenarios.Count; liveExplorerWrites=$false}

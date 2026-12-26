#requires -Version 5.1
# Exercise only the selected pure functions with synthetic state and no machine access.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$source=Get-Content "$root\desktop\host\SystemActions.ps1" -Raw -Encoding UTF8
$tokens=$null;$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$errors)
if ($errors.Count -or $source.Contains('"') -or $source.Length -gt 30000) { throw 'Invalid command resource' }
function Assert-Equal($a,$b) { if ($a -cne $b) { throw ('Expected '+$b+' got '+$a) } }
$pure=$tree.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Apply-Numbers'},$true)
Assert-Equal $pure.Count 1
. ([scriptblock]::Create($pure[0].Extent.Text))
$memory=@{}
$records=@{}
function Assert-UpdateScope($restore) {
    if ($managedAfterPreview) { throw 'Managed after preview' }
}
function Confirm-Change($summary) {
    if (!$summary) { throw 'Empty preview' }
    if ($changeRecord) { $records.Updates.items[0].after='1' }
}
function Snapshot($group) { $records[$group] }
function Save-State($group,$data) { $records[$group]=$data | ConvertTo-Json -Depth 6 | ConvertFrom-Json }
function Finish-Restore($group) { $records.Remove($group) }
function Read-Number($path,$name) { if ($memory.ContainsKey($name)) { $memory[$name] } else { 'absent' } }
function Set-Number($path,$name,$value) {
    if ($fail -eq $name) { throw 'Simulated failure' }
    if ($value -eq 'absent') { $memory.Remove($name) } else { $memory[$name]=$value }
    if ($race -eq $name) { $memory.DeferFeatureUpdatesPeriodInDays='90' }
}
function Expect-Failure($fn,$message) {
    try { & $fn } catch { if ($_.Exception.Message -like $message) {return}; throw }
    throw 'Expected failure'
}
$op='Defer'
$values=@('wu|DeferFeatureUpdatesPeriodInDays|365','wu|DeferQualityUpdatesPeriodInDays|4','au|AUOptions|3')
$managedAfterPreview=$true
Expect-Failure { Apply-Numbers Updates $values $false } 'Managed after preview'
Assert-Equal $memory.Count 0
Assert-Equal $records.Count 0
$managedAfterPreview=$false
$fail='AUOptions'
Expect-Failure { Apply-Numbers Updates $values $false } 'Simulated failure'
Assert-Equal $records.Updates.items.Count 3
Assert-Equal $memory.Count 2
$fail=''
Apply-Numbers Updates $values $true
Assert-Equal $memory.Count 0
Apply-Numbers Updates $values $false
Assert-Equal $memory.AUOptions 3
$intact=$records.Updates | ConvertTo-Json -Depth 6
$changeRecord=$true
Expect-Failure { Apply-Numbers Updates $values $true } 'Recovery record changed'
$changeRecord=$false
$records.Updates=$intact | ConvertFrom-Json
$records.Updates.items=@($records.Updates.items[0])
Expect-Failure { Apply-Numbers Updates $values $true } 'Incomplete recovery*'
$records.Updates=$intact | ConvertFrom-Json
$records.Updates.items[1].path='other'
Expect-Failure { Apply-Numbers Updates $values $true } 'Invalid recovery*'
$records.Updates=$intact | ConvertFrom-Json
$records.Updates.items[1].before='0'
Expect-Failure { Apply-Numbers Updates $values $true } 'Invalid recovery*'
$records.Updates=$intact | ConvertFrom-Json
$records.Updates.items[1]=$records.Updates.items[0]
Expect-Failure { Apply-Numbers Updates $values $true } 'Invalid recovery*'
$records.Updates=$intact | ConvertFrom-Json
Assert-Equal $memory.Count 3
$memory.AUOptions='2'
Expect-Failure { Apply-Numbers Updates $values $true } 'External change*'
Assert-Equal $memory.Count 3
$memory.AUOptions='3'
$race='AUOptions'
Expect-Failure { Apply-Numbers Updates $values $true } 'Final verification*'
Assert-Equal $records.Count 1
$race=''
$memory.DeferFeatureUpdatesPeriodInDays='365'
Apply-Numbers Updates $values $true
Assert-Equal $records.Count 0
$memory.AUOptions='0'
Expect-Failure { Apply-Numbers Updates $values $false } 'Existing policy*'
$memory.Clear()
$op='Disable'
Apply-Numbers Updates 'au|NoAutoUpdate|1' $false
Assert-Equal $memory.NoAutoUpdate 1
Apply-Numbers Updates 'au|NoAutoUpdate|1' $true
Assert-Equal $memory.Count 0
$memory.Enabled='0'
Apply-Numbers Ntp 'ntp|Enabled|1' $false
Apply-Numbers Ntp 'ntp|Enabled|1' $true
Assert-Equal $memory.Enabled 0
$cs=Get-Content "$root\desktop\host\SystemTools.cs" -Raw
$tsx=('config.tsx','updates.tsx','system-change.tsx','fix-problem.tsx','restore-point.tsx' | ForEach-Object { Get-Content "$root\desktop\frontend\src\$_" -Raw }) -join "`n"
foreach ($lang in 'ar','en') {
    $strings=Get-Content "$root\ui\$lang.json" -Encoding UTF8 -Raw | ConvertFrom-Json
    foreach ($match in [regex]::Matches($cs,'(?m)^\s*"(\w+)" => \(')) {
        $id=$match.Groups[1].Value
        if (!$strings.('Sys'+$id) -or !$tsx.Contains("'$id'")) { throw $id }
    }
    foreach ($key in $strings.PSObject.Properties.Name | Where-Object { $_ -match '^Sys\w+Hint$' }) {
        $id=$key.Substring(3,$key.Length-7)
        if (!$cs.Contains('"'+$id+'"') -or !$tsx.Contains("'$id'") -or !$strings.('Sys'+$id)) { throw $key }
    }
}
# Isolate only the Features branch. No command in any other operation is evaluated.
$branch=$source.Substring($source.IndexOf('            $restore=$op -eq ''FeatureRestore'''))
$branch=($branch -split '(?m)^        \}\r?\n        \{ \$_ -in ''Defer''',2)[0]
if (!$branch.Contains('Enable-WindowsOptionalFeature') -or $branch.Contains('Get-CimInstance')) { throw 'Feature fixture boundary' }
function Get-FeatureState($name) { $memory[$name] }
function Enable-WindowsOptionalFeature([switch]$Online,$FeatureName,[switch]$NoRestart) {
    if (!$Online -or !$NoRestart) { throw 'Unexpected options' }
    if ($fail -eq $FeatureName) { throw 'Simulated feature failure' }
    $memory[$FeatureName]='Enabled'
    @{ RestartNeeded=$false }
}
function Disable-WindowsOptionalFeature([switch]$Online,$FeatureName,[switch]$NoRestart) {
    if (!$NoRestart -or !$Online) { throw 'Unexpected options' }
    $memory[$FeatureName]='Disabled'
    @{ RestartNeeded=$false }
}
function Set-ItemProperty($LiteralPath,$Name,$Value) {
    $records[$Name]=$Value | ConvertFrom-Json
    $script:serialized=$Value
}
function Get-Item($path) {
    $mock=New-Object psobject
    $mock | Add-Member ScriptMethod GetValue { $script:serialized }
    $mock
}
$allowed='NetFx3','DirectPlay','WindowsMediaPlayer','VirtualMachinePlatform'
$selection=$allowed -join ','
$allowed+='LegacyComponents'
$memory=@{NetFx3='Enabled';DirectPlay='Disabled';WindowsMediaPlayer='Disabled';VirtualMachinePlatform='Disabled'}
$memory.LegacyComponents='Disabled'
$op='Features'
$fail='WindowsMediaPlayer'
$action=[scriptblock]::Create($branch)
Expect-Failure $action 'Simulated feature failure'
Assert-Equal ($records.Features.names -join ',') 'LegacyComponents,DirectPlay,WindowsMediaPlayer'
$op='FeatureRestore'
& $action
Assert-Equal $memory.NetFx3 Enabled
Assert-Equal $memory.DirectPlay Disabled
Assert-Equal $memory.LegacyComponents Disabled
Assert-Equal $records.Count 0
$memory.LegacyComponents='Enabled'
$selection='DirectPlay'
$op='Features'
& $action
Assert-Equal ($records.Features.names -join ',') 'DirectPlay'
$op='FeatureRestore'
& $action
Assert-Equal $memory.DirectPlay Disabled
Assert-Equal $memory.LegacyComponents Enabled
Assert-Equal $records.Count 0
'PASS: command grammar, simulated profile and NTP apply, partial feature recovery, policy and conflict refusal, bilingual routes.'

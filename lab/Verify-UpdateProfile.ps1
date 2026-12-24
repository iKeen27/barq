#requires -Version 5.1
# Use only the pure resolver and staged history with fake platform readers.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $root ('.verification\profile-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $stage
$source=Get-Content "$root\desktop\DesktopUpdateProfile.ps1" -Raw
$pure=$source.Substring(0,$source.IndexOf('function Read-UpdateProfile'))
if ($pure -match 'Microsoft.Win32.Registry|Get-ItemProperty') { throw 'Unexpected registry access' }
. ([scriptblock]::Create($pure))
function Check($actual,$wanted) { if ($actual -cne $wanted) { throw "Expected $wanted but got $actual" } }
$wu='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$au=$wu+'\AU'
$values=@{}
Check (Resolve-UpdateProfile $null $values) None
$values[$au+'\NoAutoUpdate']='1'
Check (Resolve-UpdateProfile $null $values) External
Check (Resolve-UpdateProfile '{' $values) Invalid
foreach ($mode in 'Disable','Defer') {
    $spec=if ($mode -eq 'Disable') { @{NoAutoUpdate='1'} } else {
        @{DeferFeatureUpdates='1';DeferFeatureUpdatesPeriodInDays='365';DeferQualityUpdates='1';DeferQualityUpdatesPeriodInDays='4';ExcludeWUDriversInQualityUpdate='1';NoAutoUpdate='0';AUOptions='3'}
    }
    $values=@{}
    $items=@(foreach ($name in $spec.Keys) {
        $path=if ($name -in 'NoAutoUpdate','AUOptions') { $au } else { $wu }
        $values[$path+'\'+$name]=$spec[$name]
        @{name=$name;path=$path;before='absent';after=$spec[$name]}
    })
    $saved=@{mode=$mode;items=$items} | ConvertTo-Json -Depth 5
    Check (Resolve-UpdateProfile $saved $values) $mode
    $values[$wu+'\Other']='1'
    Check (Resolve-UpdateProfile $saved $values) Additional
    $values[$au+'\NoAutoUpdate']='OtherType'
    Check (Resolve-UpdateProfile $saved $values) Conflict
    $values.Remove($wu+'\Other')
    $values.Remove($au+'\NoAutoUpdate')
    Check (Resolve-UpdateProfile $saved $values) Partial
    $items[0].path='wrong'
    $bad=@{mode=$mode;items=$items} | ConvertTo-Json -Depth 5
    Check (Resolve-UpdateProfile $bad $values) Invalid
}
foreach ($lang in 'ar','en') {
    $locale=Get-Content "$root\ui\$lang.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($suffix in 'Title','Refresh','None','External','Invalid','Unknown','Conflict','Partial','Additional','Disable','Defer') {
        if (!$locale.('SysProfile'+$suffix)) { throw $suffix }
    }
}
Copy-Item "$root\desktop\DesktopHistory.ps1" $stage
Set-Content "$stage\DesktopUpdateProfile.ps1" 'function Read-UpdateProfile { return $fixtureState }'
Set-Content "$stage\WindowsUpdate.ps1" @'
if ($deny) { throw 'History unavailable' }
[pscustomobject]@{historyStatus='Observed';history=@([pscustomobject]@{title='Sample';dateUtc=[datetime]::UtcNow;result=2});restartRequired=$false}
'@
$fixtureState='Disable'
$deny=$true
$data=& "$stage\DesktopHistory.ps1" | ConvertFrom-Json
Check $data.profileState Disable
Check $data.historyStatus Unavailable
$deny=$false
$fixtureState='Unknown'
$data=& "$stage\DesktopHistory.ps1" | ConvertFrom-Json
Check $data.profileState Unknown
Check $data.history[0].title Sample
'PASS: synthetic policy comparisons, invalid record, changed type, partial state, bilingual messages and independent history failures.'

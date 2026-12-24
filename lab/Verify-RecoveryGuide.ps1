#requires -Version 5.1
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $root ('.verification\guide-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$stage\ui"
foreach ($lang in 'ar','en') { Copy-Item "$root\ui\$lang.json" "$stage\ui" }
$script=Get-Content "$root\desktop\DesktopRecoveryGuide.ps1" -Raw -Encoding UTF8
Copy-Item "$root\desktop\DesktopUpdateProfile.ps1" $stage
$script=$script -replace '(?ms)^function Read-GuideRecord.*?^}', 'function Read-GuideRecord($Name) { $fixture[$Name] }'
if ($script -match 'Microsoft.Win32.Registry|Get-ItemProperty') { throw 'Reader not isolated' }
$path=Join-Path $stage 'DesktopRecoveryGuide.ps1'
Set-Content -LiteralPath $path -Value $script -Encoding UTF8
function Read-Guide($section) { & $path -Section $section | ConvertFrom-Json }
function Require($text,$value) { if (!$text.Contains($value)) { throw "Missing $value in $text" } }
$fixture=@{
    Features=@{names=@('NetFx3','WindowsMediaPlayer','LegacyComponents','DirectPlay')}
    Ntp=@{items=@(@{path='HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpServer';name='Enabled';before='0';after='1'})}
    Boot=@{before='absent';after='Legacy';recovery='unknown-instruction'}
    Daily=@{task='Barq Registry Backup';before='absent'}
    Ssh=@{before='NotPresent';after='Installed'}
    Updates=@{mode='Disable';items=@(@{path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU';name='NoAutoUpdate';before='absent';after='1'})}
}
$config=Read-Guide Config
Require $config 'LegacyComponents'
Require $config 'DirectPlay'
$updates=Read-Guide Updates
foreach ($lang in 'ar','en') {
    $locale=Get-Content "$stage\ui\$lang.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($id in 'Intro','Daily','Boot','Features','Ntp','Ssh') { Require $config $locale.('SysGuide'+$id) }
    Require $updates $locale.SysGuideUpdates
}
foreach ($field in 'NetFx3','WindowsMediaPlayer','Enabled  [1 -> 0]','bcdedit /deletevalue','EnablePeriodicBackup','OpenSSH Server') { Require $config $field }
Require $updates 'NoAutoUpdate  [1 -> absent]'
if ($config -match 'unknown-instruction|NoAutoUpdate' -or $updates -match 'bcdedit|NetFx3') { throw 'Unexpected record' }
$fixture.Updates.mode='Defer'
Require (Read-Guide Updates) $locale.SysGuideInvalid
$fixture.Boot.before='unknown-instruction'
$fixture.Features.names=@('unknown-instruction')
$config=Read-Guide Config
Require $config $locale.SysGuideInvalid
if ($config -match 'unknown-instruction|bcdedit') { throw 'Unsafe guide text' }
$fixture.Clear()
try { Read-Guide Config; throw 'Unexpected empty export' } catch { if ($_.Exception.Message -ne 'No active recovery records') { throw } }
'PASS: bilingual guide, six groups, section isolation, malformed records, empty export and untrusted text.'

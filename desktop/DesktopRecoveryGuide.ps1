#requires -Version 5.1
param([Parameter(Mandatory)][ValidateSet('Config','Updates')][string]$Section)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'DesktopUpdateProfile.ps1')
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)

function Read-GuideRecord($Name) {
    $key=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Barq\SystemRecovery')
    try {
        if (!$key -or $Name -notin $key.GetValueNames()) { return }
        if ($key.GetValueKind($Name) -ne 'String') { throw 'Invalid type' }
        $json=$key.GetValue($Name)
        if ($json.Length -gt 16384) { throw 'Invalid size' }
        $json | ConvertFrom-Json
    } finally { if ($key) { $key.Dispose() } }
}

# Never include free-form instructions or paths from a recovery record.
function Format-GuideEntry($name,$record) {
    switch ($name) {
        'Updates' {
            foreach ($field in Get-UpdateFields $record) {
                $field.path.Replace('HKLM:\','HKLM\')+'  /  '+$field.name+'  ['+$field.value+' -> absent]'
            }
        }
        'Ntp' {
            $path='HKLM\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpServer'
            $item=$record.items[0]
            if ($record.items -isnot [array] -or $record.items.Count -ne 1 -or $item.before -isnot [string] -or $item.path -cne $path.Replace('HKLM\','HKLM:\') -or
                $item.name -cne 'Enabled' -or $item.after -cne '1' -or $item.before -cnotin '0','absent') { throw 'Invalid provider' }
            "$path  /  Enabled  [1 -> $($item.before)]"
        }
        'Daily' {
            if ($record.before -isnot [string] -or $record.task -cne 'Barq Registry Backup' -or $record.before -cnotin 'absent','0','1') { throw 'Invalid task' }
            "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager  /  EnablePeriodicBackup  [1 -> $($record.before)]"
        }
        'Boot' {
            if ($record.before -isnot [string] -or $record.after -isnot [string] -or $record.before -cnotin 'Standard','Legacy','absent' -or $record.after -cnotin 'Legacy','Standard') { throw 'Invalid boot state' }
            "bootmenupolicy  [$($record.after) -> $($record.before)]"
            if ($record.before -ceq 'absent') { 'bcdedit /deletevalue {current} bootmenupolicy' }
            else { 'bcdedit /set {current} bootmenupolicy '+$record.before }
        }
        'Features' {
            if ($record.names -isnot [array] -or !$record.names.Count) { throw 'No feature names' }
            foreach ($component in $record.names) {
                if ($component -isnot [string]) { throw 'Invalid component' }
                if ($component -cnotin 'NetFx3','NetFx4-AdvSrvs','Microsoft-Hyper-V-All','WindowsMediaPlayer','DirectPlay','LegacyComponents','ServicesForNFS-ClientOnly','Containers-DisposableClientVM','Microsoft-Windows-Subsystem-Linux','VirtualMachinePlatform') { throw 'Unexpected component' }
                "$component  [Enabled -> Disabled]"
            }
        }
        'Ssh' {
            if ($record.before -cne 'NotPresent' -or $record.after -cne 'Installed') { throw 'Invalid capability' }
            'OpenSSH Server  [Installed -> NotPresent]'
        }
    }
}

$languages=foreach ($language in 'ar','en') {
    Get-Content (Join-Path $PSScriptRoot "ui\$language.json") -Raw -Encoding UTF8 | ConvertFrom-Json
}
$names=if ($Section -eq 'Updates') { 'Updates' } else { 'Features','Boot','Daily','Ntp','Ssh' }
$lines=@('Barq / '+$Section+' / '+[DateTime]::UtcNow.ToString('u'))
$lines+=@($languages.SysGuideIntro)
$found=$false
foreach ($name in $names) {
    try {
        $record=Read-GuideRecord $name
        if (!$record) { continue }
        $details=@(Format-GuideEntry $name $record)
        $key='SysGuide'+$name
        $lines+=@('',"=== $name ===")+@($languages.$key)+$details
    } catch { $lines+=@('',"=== $name ===")+@($languages.SysGuideInvalid) }
    $found=$true
}
if (!$found) { throw 'No active recovery records' }
ConvertTo-Json -InputObject ($lines -join [Environment]::NewLine) -Compress

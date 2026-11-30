$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('ethernet-local-' + [guid]::NewGuid().ToString('N')))).FullName
$source = [IO.Directory]::CreateDirectory((Join-Path $work 'Isolated copy')).FullName
$entry = Join-Path $source 'EthernetSettings.ps1'
$recovery = Join-Path $work 'Recovery'
$state = Join-Path $work 'Adapter.txt'
$nic = 'c872a75e-fe17-4d4d-9a78-b5ca75410254'
$body = [IO.File]::ReadAllText((Join-Path $package 'EthernetSettings.ps1'))
$begin = $body.IndexOf('function Select-LocalEthernetRow {')
$end = if ($begin -ge 0) { $body.IndexOf('if ($Action -eq ''Inspect'')',$begin) } else { -1 }
$scope = 'Join-Path ([Environment]::GetFolderPath(''LocalApplicationData'')) "Barq\EthernetRecovery\$Id\$($InterfaceGuid.ToString())"'
$import = 'Import-Module -Name $inboxModule'
$setter = 'NetAdapter\Set-NetAdapterAdvancedProperty -InputObject $fresh.propertyInstance -RegistryValue $target -NoRestart -Confirm:$false | Out-Null'
if ($end -lt 0 -or !$body.Contains($scope) -or !$body.Contains($import) -or !$body.Contains($setter)) {
    throw 'Cannot isolate the source writer and recovery folder.'
}
$mock = @'
function Select-LocalEthernetRow {
    $path = '<STATE>'
    $value = [IO.File]::ReadAllText($path)
    if ($value -eq 'Unavailable' -or $AdapterGuid.ToString() -cne '<GUID>') { return }
    $backup = Join-Path (Get-RecoveryFolder $AdapterGuid) 'Original.bin'
    [pscustomobject]@{adapter='Fixture Adapter'; guid=$AdapterGuid.ToString(); current=$value
        driver='1.2.3.4'; property='*EEE'; driverKey=@{key='0001'; inf='fixture.inf'}
        values=@(@{value='0'},@{value='1'},@{value='2'}); token=$value; hasRecovery=[IO.File]::Exists($backup)}
}
'@
$mock = $mock.Replace('<STATE>',$state.Replace("'","''")).Replace('<GUID>',$nic)
$body = $body.Substring(0,$begin) + $mock + "`r`n" + $body.Substring($end)
$body = $body.Replace($scope,('Join-Path ''{0}'' "$Id\$($InterfaceGuid.ToString())"' -f $recovery.Replace("'","''")))
$body = $body.Replace($import,'$null = $inboxModule')
$body = $body.Replace($setter,('if ([IO.File]::Exists(''{0}.denied'')) {{ throw [UnauthorizedAccessException]::new(''Fixture write denied.'') }}; [IO.File]::WriteAllText(''{0}'',$target)' -f $state.Replace("'","''")))
[IO.File]::WriteAllText($entry,$body)
[IO.File]::WriteAllText($state,'1')
$operation = @{Id='EthernetEee'; AdapterGuid=$nic; Confirm=$false}

function Assert-Status($Result,[string]$Expected) {
    if ($Result.status -cne $Expected) { throw "Expected $Expected, got $($Result.status)." }
}
Assert-Status (& $entry @operation -Action Apply -Expected 1 -Desired 0) 'EthernetLocalRequired'
Assert-Status (& $entry @operation -Action Apply -AtPhysicalConsole -Expected 2 -Desired 0) 'TweakExternalChange'
[IO.File]::WriteAllText("$state.denied",'Decline the next write')
$denied = $false
try { $null = & $entry @operation -Action Apply -AtPhysicalConsole -Expected 1 -Desired 0 }
catch [UnauthorizedAccessException] { $denied = $true }
$saved = Join-Path $recovery "EthernetEee\$nic"
if (!$denied -or ![IO.File]::Exists((Join-Path $saved 'Original.bin')) -or [IO.File]::ReadAllText($state) -cne '1') {
    throw 'A failed driver write must leave the original and its recovery intact.'
}
Assert-Status (& $entry @operation -Action Restore -AtPhysicalConsole) 'EthernetOriginalStored'
[IO.File]::Move("$state.denied","$state.denied-tested")
Assert-Status (& $entry @operation -Action Apply -AtPhysicalConsole -Expected 1 -Desired 0) 'EthernetValueStored'
Assert-Status (& $entry @operation -Action Apply -AtPhysicalConsole -Expected 0 -Desired 0) 'TweakAlreadySet'
[IO.Directory]::Move($source,(Join-Path $work 'Moved isolated copy'))
$stable = Join-Path $saved 'EthernetSettings.ps1'
[IO.File]::WriteAllText($state,'2')
Assert-Status (& $stable @operation -Action Restore -AtPhysicalConsole) 'TweakExternalChange'
if ([IO.File]::ReadAllText($state) -cne '2') { throw 'Restore replaced an unrelated driver change.' }
[IO.File]::WriteAllText($state,'0')
Assert-Status (& $stable @operation -Action Restore -AtPhysicalConsole) 'EthernetOriginalStored'
if ([IO.File]::ReadAllText($state) -cne '1') { throw 'The independent script did not restore the original.' }
[pscustomobject]@{fixture='Verified'; localConsent=$true; stalePreview=$true; deniedWrite=$true
    repeatedApply=$true; conflictPreserved=$true; restoredAfterMove=$true; nativeNicWrite=$false}

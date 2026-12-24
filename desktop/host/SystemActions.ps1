# Embedded in the desktop host. No command, file or script input from the web view.
$ErrorActionPreference='Stop'
$env:PSModulePath=Join-Path $PSHOME 'Modules'
$sys=[Environment]::SystemDirectory
$root='HKLM:\SOFTWARE\Barq\SystemRecovery'
$restart=$false
function Confirm-Change($summary) {
    Write-Host $summary -ForegroundColor Cyan
    Write-Host ('Recovery records: '+$root)
    if ((Read-Host 'Type YES to proceed / اكتب YES للتنفيذ') -cne 'YES') { exit 2 }
}
function Snapshot($name) {
    $k=Get-Item -LiteralPath $root -ErrorAction SilentlyContinue
    if ($k -and $k.GetValueNames() -contains $name) {
        if ($k.GetValueKind($name) -ne 'String') { throw 'Invalid backup' }
        return $k.GetValue($name) | ConvertFrom-Json
    }
}
function Save-State($name,$data) {
    if (Snapshot $name) { throw 'Restore the previous Barq change first.' }
    if (!(Test-Path $root)) { New-Item -Path $root -Force | Out-Null }
    $data.recovery=switch ($name) {
        'Features' { 'Run OptionalFeatures.exe and disable only the listed components after checking dependencies.' }
        'Ssh' { 'Remove OpenSSH Server from Windows Optional Features. Check the TCP 22 firewall rule.' }
        'Boot' { 'In elevated Command Prompt use bcdedit /set {current} bootmenupolicy with the before value. For absent use bcdedit /deletevalue {current} bootmenupolicy.' }
        'Daily' { 'Remove the Barq Registry Backup task only if unchanged. Restore EnablePeriodicBackup under HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager to before. For absent remove that value only.' }
        'Updates' { 'Use Registry Editor. Only if current matches after, restore each listed DWORD to before. For absent remove only that value. Restart Windows.' }
        'Ntp' { 'Restore the listed provider DWORD to before if still at after. For absent remove the value only. Restart Windows.' }
    }
    $json=ConvertTo-Json $data -Compress -Depth 6
    New-ItemProperty -LiteralPath $root -Name $name -PropertyType String -Value $json | Out-Null
    if ((Get-Item $root).GetValue($name) -cne $json) { throw 'Backup verification failed' }
}
function Finish-Restore($name) {
    Rename-ItemProperty -LiteralPath $root -Name $name -NewName ($name+'-Restored-'+[guid]::NewGuid().ToString('N'))
}
function Read-Number($path,$name) {
    if (!(Test-Path -LiteralPath $path)) { return 'absent' }
    $key=Get-Item -LiteralPath $path
    if ($key.GetValueNames() -notcontains $name) { return 'absent' }
    if ($key.GetValueKind($name) -ne 'DWord') { throw 'Unexpected registry type' }
    [string]$key.GetValue($name)
}
function Set-Number($path,$name,$value) {
    if ($value -eq 'absent') {
        if ((Read-Number $path $name) -ne 'absent') { Remove-ItemProperty -LiteralPath $path -Name $name }
    } else {
        if (!(Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
        New-ItemProperty -LiteralPath $path -Name $name -Value ([int]$value) -PropertyType DWord -Force | Out-Null
    }
    if ((Read-Number $path $name) -ne [string]$value) { throw 'Verification failed' }
}
function Assert-UpdateScope($restore) {
    $device=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $edition=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).EditionID
    if ($device.PartOfDomain -ne $false -or $edition -notmatch '^(Professional|Enterprise|Education)(N)?$' -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts\*') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update')) { throw 'Managed or unsupported Windows edition' }
    if (!$restore) {
        $path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
        foreach ($key in $path,($path+'\AU')) {
            if ((Test-Path $key) -and (Get-Item $key).ValueCount) { throw 'Windows Update policies already present' }
        }
    }
}
function Apply-Numbers($group,$definitions,$restore) {
    $backup=Snapshot $group
    if ($restore -and (!$backup -or !$backup.items.Count)) { throw 'No Barq backup' }
    if ($restore -and ($backup.items -isnot [array] -or $backup.items.Count -ne @($definitions).Count)) {
        throw 'Incomplete recovery record'
    }
    if ($restore) { $signature=ConvertTo-Json $backup -Depth 6 -Compress }
    if (!$restore -and $backup) { throw 'Restore the previous Barq change first' }
    $plan=@()
    $expected=@()
    foreach ($def in $definitions) {
        $path,$name,$value=$def.Split('|')
        $from=Read-Number $path $name
        if ($restore) {
            $item=@($backup.items | Where-Object name -eq $name)
            if ($item.Count -ne 1 -or $item[0].path -cne $path -or $item[0].name -cne $name -or
                $item[0].after -isnot [string] -or $item[0].after -cne $value -or
                $item[0].before -isnot [string] -or $item[0].before -cnotin 'absent','0' -or
                ($group -eq 'Updates' -and $item[0].before -cne 'absent')) { throw 'Invalid recovery record' }
            $value=$item[0].before
            $expected+=@{path=$path;name=$name;before=$from;after=$value}
            if ($from -eq $value) { continue }
            if ($from -ne $item[0].after) { throw 'External change detected' }
        } elseif ($group -eq 'Updates' -and $from -ne 'absent') { throw ('Existing policy: '+$name) }
        elseif ($from -eq $value) { continue }
        elseif ($from -notin 'absent','0','1') { throw 'Unexpected setting' }
        $plan+=@{path=$path;name=$name;before=$from;after=$value}
    }
    if (!$plan.Count -and !$restore) { exit 4 }
    $summary=($plan | ForEach-Object { $_.name+': '+$_.before+' -> '+$_.after }) -join [Environment]::NewLine
    if (!$summary) { $summary='Settings already restored. Archive the matching Barq record.' }
    Confirm-Change $summary
    if ($group -eq 'Updates') { Assert-UpdateScope $restore }
    if ($restore -and (ConvertTo-Json (Snapshot $group) -Depth 6 -Compress) -cne $signature) { throw 'Recovery record changed' }
    if (!$restore) { $expected=$plan }
    foreach ($entry in $expected) {
        if ((Read-Number $entry.path $entry.name) -ne $entry.before) { throw 'External change detected' }
    }
    if (!$restore) { Save-State $group @{items=$plan;mode=$op} }
    foreach ($entry in $plan) {
        if ((Read-Number $entry.path $entry.name) -ne $entry.before) { throw 'External change detected' }
        Set-Number $entry.path $entry.name $entry.after
    }
    foreach ($entry in $expected) {
        if ((Read-Number $entry.path $entry.name) -ne $entry.after) { throw 'Final verification failed' }
    }
    if ($restore) {
        if ((ConvertTo-Json (Snapshot $group) -Depth 6 -Compress) -cne $signature) { throw 'Recovery record changed' }
        Finish-Restore $group
    }
}
function Get-FeatureState($name) {
    $state=[string](Get-WindowsOptionalFeature -Online -FeatureName $name).State
    if ($state -notin 'Enabled','Disabled') { throw ($name+': '+$state) }
    $state
}
function Get-BootMode {
    $data=& $sys\bcdedit.exe /enum '{current}'
    if ($LASTEXITCODE) { throw 'Boot configuration unavailable' }
    $line=$data | Where-Object { $_ -match '^\s*bootmenupolicy\s+' }
    if (!$line) { return 'absent' }
    if ($line -match '\s(Legacy|Standard)\s*$') { return $Matches[1] }
    throw 'Unsupported boot policy'
}
function Confirm-CurrentRecord($name,$original) {
    if ((ConvertTo-Json (Snapshot $name) -Depth 6 -Compress) -cne (ConvertTo-Json $original -Depth 6 -Compress)) {
        throw 'Recovery record changed'
    }
}
function Read-DailyTask {
    $name='Barq Registry Backup'
    $tasks=@(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop | Where-Object TaskName -eq $name)
    if (!$tasks.Count) { return 'absent' }
    $task=$tasks[0]
    if ($tasks.Count -ne 1 -or $task.Actions.Count -ne 1 -or
        $task.Actions[0].Execute -ne (Join-Path $sys 'schtasks.exe') -or
        $task.Actions[0].Arguments -cne '/Run /TN \Microsoft\Windows\Registry\RegIdleBackup' -or
        $task.Actions[0].WorkingDirectory -or $task.Description -cne 'Barq daily registry backup' -or
        $task.Principal.UserId -notin 'SYSTEM','NT AUTHORITY\SYSTEM','S-1-5-18' -or
        !$task.Settings.Enabled -or $task.Triggers.Count -ne 1 -or !$task.Triggers[0].Enabled -or
        $task.Triggers[0].StartBoundary -notmatch 'T00:30:00(?:\.0+)?(?:Z|[+-]\d\d:\d\d)?$' -or
        $task.Triggers[0].EndBoundary -or $task.Triggers[0].Repetition.Interval -or
        $task.Triggers[0].DaysInterval -ne 1) { throw 'Task changed' }
    $xml=Export-ScheduledTask -TaskName $name -TaskPath '\' -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($xml)) { throw 'Task unavailable' }
    return $xml
}
function Read-SshState {
    $status=[string](Get-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' -ErrorAction Stop).State
    $services=@(Get-Service -ErrorAction Stop | Where-Object Name -eq sshd)
    $rules=@(Get-NetFirewallRule -ErrorAction Stop | Where-Object Name -eq 'OpenSSH-Server-In-TCP')
    if ($services.Count -gt 1 -or $rules.Count -gt 1) { throw 'Ambiguous SSH state' }
    $service=$services[0]
    $rule=$rules[0]
    [ordered]@{status=$status;service=[bool]$service;startup=[string]$service.StartType;runtime=[string]$service.Status
        firewall=[bool]$rule;enabled=[string]$rule.Enabled;profile=[string]$rule.Profile;action=[string]$rule.Action}
}
function Invoke-Operation {
    $allowed='NetFx3','NetFx4-AdvSrvs','Microsoft-Hyper-V-All','WindowsMediaPlayer','DirectPlay','LegacyComponents','ServicesForNFS-ClientOnly','Containers-DisposableClientVM','Microsoft-Windows-Subsystem-Linux','VirtualMachinePlatform'
    switch ($op) {
        { $_ -in 'Features','FeatureRestore' } {
            $restore=$op -eq 'FeatureRestore'
            $record=Snapshot Features
            if ($restore -and !$record) { throw 'No feature backup' }
            if (!$restore -and $record) { throw 'Restore prior feature group first' }
            $names=if ($restore) { $record.names } else { $selection.Split(',') }
            if (!$restore -and $names -contains 'DirectPlay') {
                $names=@('LegacyComponents')+@($names)
            }
            $change=@()
            foreach ($name in $names) {
                if ($name -notin $allowed) { throw 'Unknown feature' }
                $state=Get-FeatureState $name
                Write-Host $name $state
                if ($state -eq $(if ($restore) {'Enabled'} else {'Disabled'})) { $change+=$name }
            }
            if (!$change.Count -and !$restore) { exit 4 }
            if ($restore) { [array]::Reverse($change) }
            Confirm-Change ($op+': '+($change -join ', '))
            if (!$restore) { Save-State Features @{names=@();before='Disabled';after='Enabled'} }
            foreach ($name in $change) {
                $current=Get-FeatureState $name
                if ($restore) {
                    if ($current -ne 'Enabled') { throw 'Feature changed' }
                    if ($name -eq 'LegacyComponents' -and (Get-FeatureState DirectPlay) -ne 'Disabled') {
                        throw 'Restore DirectPlay before disabling Legacy Components.'
                    }
                    $r=Disable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart
                } else {
                    if ($current -ne 'Disabled') { throw 'Feature changed' }
                    if ($name -eq 'DirectPlay' -and (Get-FeatureState LegacyComponents) -ne 'Enabled') {
                        throw 'Legacy Components is not ready.'
                    }
                    # Journal only the component about to be attempted, never the rest of the queue.
                    $journal=Snapshot Features
                    $journal.names=@($journal.names)+$name
                    $json=ConvertTo-Json $journal -Depth 4 -Compress
                    Set-ItemProperty -LiteralPath $root -Name Features -Value $json
                    if ((Get-Item $root).GetValue('Features') -cne $json) { throw 'Feature journal mismatch' }
                    $r=Enable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart
                }
                if ($r.RestartNeeded) { $script:restart=$true }
                elseif ((Get-FeatureState $name) -eq $current) { throw 'Feature verification failed' }
            }
            if ($restore -and !$script:restart) { Finish-Restore Features }
        }
        { $_ -in 'Defer','Disable','Default' } {
            Assert-UpdateScope ($op -eq 'Default')
            $wu='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
            $au=$wu+'\AU'
            $profile=if ($op -eq 'Default') { (Snapshot Updates).mode } else { $op }
            if ($profile -notin 'Disable','Defer') { throw 'No valid Barq profile' }
            $values=if ($profile -eq 'Disable') { $au+'|NoAutoUpdate|1' } else {
                $wu+'|DeferFeatureUpdates|1'
                $wu+'|DeferFeatureUpdatesPeriodInDays|365'
                $wu+'|DeferQualityUpdates|1'
                $wu+'|DeferQualityUpdatesPeriodInDays|4'
                $wu+'|ExcludeWUDriversInQualityUpdate|1'
                $au+'|NoAutoUpdate|0'
                $au+'|AUOptions|3'
            }
            Apply-Numbers Updates $values ($op -eq 'Default')
            if ($op -eq 'Disable') {
                # Optional runtime stop only. Never change service startup modes or task permissions.
                $service=Get-Service wuauserv
                $task=Get-ScheduledTask -TaskPath '\Microsoft\Windows\WindowsUpdate\' -TaskName 'Scheduled Start' -ErrorAction SilentlyContinue
                if ($service.Status -eq 'Running' -or $task.State -eq 'Running') {
                    Write-Host ('wuauserv: '+$service.Status+' / Scheduled Start: '+$task.State)
                    if ((Read-Host 'Optional: STOP to interrupt active downloads now / اكتب STOP لإيقاف التنزيل الحالي أو Enter للتخطي') -ceq 'STOP') {
                        if ($task.State -eq 'Running') {
                            Stop-ScheduledTask -InputObject $task
                            if ((Get-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath).State -eq 'Running') { throw 'Update task still running' }
                        }
                        if ($service.Status -eq 'Running') {
                            Stop-Service wuauserv
                            if ((Get-Service wuauserv).Status -ne 'Stopped') { throw 'Update service still running' }
                        }
                    }
                }
            }
            $script:restart=$true
        }
        { $_ -in 'Ntp','NtpRestore' } {
            $time='HKLM:\SYSTEM\CurrentControlSet\Services\W32Time'
            if (Test-Path 'HKLM:\SOFTWARE\Policies\Microsoft\W32Time') { throw 'Time policy present' }
            Apply-Numbers Ntp @(($time+'\TimeProviders\NtpServer|Enabled|1')) ($op -eq 'NtpRestore')
            $script:restart=$true
        }
        { $_ -in 'F8On','F8Off','F8Restore' } {
            $old=Get-BootMode
            $record=Snapshot Boot
            if ($op -eq 'F8Restore') {
                if (!$record -or $record.before -isnot [string] -or $record.after -isnot [string] -or
                    $record.after -notin 'Standard','Legacy' -or $old -notin $record.before,$record.after -or
                    $record.before -notin 'absent','Standard','Legacy') { throw 'Boot conflict' }
                $new=$record.before
            } else {
                $new=if ($op -eq 'F8On') {'Legacy'} else {'Standard'}
                if ($new -eq $old) { exit 4 }
            }
            Confirm-Change ('Boot menu: '+$old+' -> '+$new+'. Keep your BitLocker recovery key available.')
            if ($op -eq 'F8Restore') { Confirm-CurrentRecord Boot $record }
            if ((Get-BootMode) -ne $old) { throw 'Boot change detected' }
            if ($op -ne 'F8Restore') { Save-State Boot @{before=$old;after=$new} }
            if ($new -ne $old) {
                if ($new -eq 'absent') { & $sys\bcdedit.exe /deletevalue '{current}' bootmenupolicy }
                else { & $sys\bcdedit.exe /set '{current}' bootmenupolicy $new }
                if ($LASTEXITCODE -or (Get-BootMode) -ne $new) { throw 'Boot verification failed' }
            }
            if ($op -eq 'F8Restore') { Finish-Restore Boot }
            $script:restart=$true
        }
        { $_ -in 'Daily','DailyRestore' } {
            $name='Barq Registry Backup'
            $path='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager'
            $existing=Read-DailyTask
            $job='\Microsoft\Windows\Registry\RegIdleBackup'
            $exe=Join-Path $sys 'schtasks.exe'
            $argsText='/Run /TN '+$job
            if ($op -eq 'Daily') {
                if ($existing -ne 'absent' -or !(Get-ScheduledTask -TaskPath '\Microsoft\Windows\Registry\' -TaskName RegIdleBackup)) { throw 'Task conflict' }
                $old=Read-Number $path EnablePeriodicBackup
                if ($old -notin '0','1','absent') { throw 'Unsupported state' }
                Confirm-Change ('EnablePeriodicBackup: '+$old+' -> 1. Schedule RegIdleBackup at 00:30.')
                if ((Read-DailyTask) -cne $existing -or (Read-Number $path EnablePeriodicBackup) -ne $old) { throw 'Daily backup conflict' }
                Save-State Daily @{before=$old;task=$name}
                Set-Number $path EnablePeriodicBackup 1
                $action=New-ScheduledTaskAction -Execute $exe -Argument $argsText
                $trigger=New-ScheduledTaskTrigger -Daily -At ([DateTime]::Today.AddMinutes(30))
                Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -User 'SYSTEM' -TaskPath '\' -Description 'Barq daily registry backup' | Out-Null
                if ((Read-DailyTask) -eq 'absent' -or (Read-Number $path EnablePeriodicBackup) -ne '1') { throw 'Task verification failed' }
            }
            if ($op -eq 'DailyRestore') {
                $record=Snapshot Daily
                $old=Read-Number $path EnablePeriodicBackup
                if (!$record -or $record.task -cne $name -or $record.before -isnot [string] -or
                    $record.before -notin '0','1','absent' -or $old -notin '1',$record.before) { throw 'Daily backup conflict' }
                Confirm-Change ('Remove Barq task and restore EnablePeriodicBackup: '+$record.before)
                Confirm-CurrentRecord Daily $record
                if ((Read-DailyTask) -cne $existing -or (Read-Number $path EnablePeriodicBackup) -ne $old) { throw 'Daily backup conflict' }
                if ($existing -ne 'absent') { Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false }
                if ((Read-DailyTask) -ne 'absent' -or (Read-Number $path EnablePeriodicBackup) -ne $old) { throw 'Daily backup conflict' }
                Set-Number $path EnablePeriodicBackup $record.before
                Confirm-CurrentRecord Daily $record
                Finish-Restore Daily
            }
            $script:restart=$true
        }
        { $_ -in 'Ssh','SshRestore' } {
            $cap='OpenSSH.Server~~~~0.0.1.0'
            $state=Read-SshState
            $status=$state.status
            $preview=ConvertTo-Json $state -Compress
            if ($op -eq 'Ssh') {
                if ($status -ne 'NotPresent' -or $state.service -or $state.firewall) { throw 'Existing SSH configuration or unsupported state' }
                Confirm-Change 'OpenSSH Server: absent -> installed, automatic. Windows may allow incoming TCP 22.'
                if ((ConvertTo-Json (Read-SshState) -Compress) -cne $preview) { throw 'SSH configuration changed' }
                Save-State Ssh @{before='NotPresent';after='Installed'}
                $r=Add-WindowsCapability -Online -Name $cap
                if ($r.RestartNeeded) { exit 3 }
                if ((Get-WindowsCapability -Online -Name $cap).State -ne 'Installed') { throw 'SSH install failed' }
                Set-Service sshd -StartupType Automatic
                Start-Service sshd
                $s=Get-Service sshd
                if ($s.Status -ne 'Running' -or $s.StartType -ne 'Automatic') { throw 'SSH not running' }
            } else {
                $record=Snapshot Ssh
                if ($record.before -cne 'NotPresent' -or $record.after -cne 'Installed' -or $status -notin 'Installed','NotPresent') { throw 'No matching install' }
                if (($status -eq 'Installed' -and (!$state.service -or $state.startup -ne 'Automatic')) -or
                    ($status -eq 'NotPresent' -and ($state.service -or $state.firewall))) { exit 5 }
                Confirm-Change 'Remove Barq-installed OpenSSH Server. Active SSH connections will close.'
                Confirm-CurrentRecord Ssh $record
                if ((ConvertTo-Json (Read-SshState) -Compress) -cne $preview) { throw 'SSH configuration changed' }
                if ($status -eq 'Installed') {
                    $r=Remove-WindowsCapability -Online -Name $cap
                    if ($r.RestartNeeded) { exit 3 }
                }
                $final=Read-SshState
                if ($final.status -ne 'NotPresent') { throw 'SSH still installed' }
                if ($final.service -or $final.firewall) { exit 5 }
                Confirm-CurrentRecord Ssh $record
                Finish-Restore Ssh
            }
        }
        { $_ -in 'UpdateRepair','Cache' } {
            Invoke-UpdateMaintenance $op
        }
        default { throw 'Unsupported operation' }
    }
}
function Get-CacheFiles($folder) {
    if ((Get-Item -LiteralPath $folder -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected cache' }
    foreach ($child in Get-ChildItem -LiteralPath $folder -Force) {
        if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected cache' }
        if ($child.PSIsContainer) { Get-CacheFiles $child.FullName } else { $child }
    }
}
function Read-CacheInventory($folder) {
    if ((Get-Item -LiteralPath (Split-Path $folder) -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected directory' }
    $files=@{}
    foreach ($file in Get-CacheFiles $folder) {
        if (!$file.FullName.StartsWith(($folder+'\'),[StringComparison]::OrdinalIgnoreCase)) { throw 'Unexpected path' }
        $files.Add($file.FullName,@{size=$file.Length;written=$file.LastWriteTimeUtc.Ticks;created=$file.CreationTimeUtc.Ticks})
    }
    return $files
}
function Assert-CacheMatch($before,$now) {
    if (!$now -or $before.size -ne $now.size -or $before.written -ne $now.written -or
        $before.created -ne $now.created) { throw 'Cache changed' }
}
function Remove-ReviewedCacheFile($path,$before) {
    $file=Get-Item -LiteralPath $path -Force
    $parent=$file.Directory
    while ($parent) {
        if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected directory' }
        $parent=$parent.Parent
    }
    $file.Refresh()
    if (!$file.Exists -or $file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Cache changed' }
    Assert-CacheMatch $before @{size=$file.Length;written=$file.LastWriteTimeUtc.Ticks;created=$file.CreationTimeUtc.Ticks}
    Remove-Item -LiteralPath $path -Force
}
function Read-UpdateServices {
    $states=[ordered]@{}
    foreach ($name in 'wuauserv','BITS') {
        $svc=Get-Service -Name $name -ErrorAction Stop
        if ($svc.Status -notin 'Stopped','Running' -or ($svc.Status -eq 'Running' -and
            (!$svc.CanStop -or $svc.StartType -eq 'Disabled' -or ($svc.DependentServices | Where-Object Status -ne Stopped)))) {
            throw 'Update service busy or cannot restart'
        }
        $states[$name]=[string]$svc.Status+' / '+[string]$svc.StartType
    }
    $states
}
function Invoke-UpdateMaintenance($mode) {
    $script:cleared=0
    $before=Read-UpdateServices
    $summary=($before.Keys | ForEach-Object { $_+': '+$before[$_] }) -join ', '
    if ($mode -eq 'Cache') {
        $folder=[IO.Path]::GetFullPath((Join-Path $sys '..\SoftwareDistribution\Download'))
        $files=Read-CacheInventory $folder
        if (!$files.Count) { exit 4 }
        $bytes=0L
        foreach ($entry in $files.Values) { $bytes+=$entry.size }
        $summary+=[Environment]::NewLine+$folder+[Environment]::NewLine+
            ('Permanent deletion / حذف نهائي: {0} files, {1:N0} bytes' -f $files.Count,$bytes)
    } elseif (!($before.Values -like 'Running*')) { exit 4 }
    Confirm-Change ($summary+[Environment]::NewLine+'Downloads may be interrupted.')
    $after=Read-UpdateServices
    foreach ($name in $before.Keys) {
        if ($before[$name] -ne $after[$name]) { throw 'Update service changed' }
    }
    $restartList=@()
    try {
        foreach ($name in $before.Keys) {
            if ($before[$name] -notlike 'Running*') { continue }
            if ((Read-UpdateServices)[$name] -ne $before[$name]) { throw 'Update service changed' }
            $restartList+=$name
            Stop-Service -Name $name -ErrorAction Stop
            if ((Get-Service -Name $name).Status -ne 'Stopped') { throw 'Service did not stop' }
        }
        if ($mode -eq 'Cache') {
            $current=Read-CacheInventory $folder
            if ($files.Count -ne $current.Count) { throw 'Cache changed' }
            foreach ($path in $files.Keys) { Assert-CacheMatch $files[$path] $current[$path] }
            $watch=@(Get-Service -Name wuauserv,BITS -ErrorAction Stop)
            if ($watch.Count -ne 2) { throw 'Update services unavailable' }
            foreach ($path in $files.Keys) {
                foreach ($svc in $watch) {
                    $svc.Refresh()
                    if ($svc.Status -ne 'Stopped') { throw 'Downloads active' }
                }
                Remove-ReviewedCacheFile $path $files[$path]
                $script:cleared++
            }
            if ((Read-CacheInventory $folder).Count) { throw 'Cache not empty' }
        }
    } finally {
        $failed=@()
        foreach ($name in $restartList) {
            try {
                $svc=Get-Service -Name $name -ErrorAction Stop
                if ($svc.Status -eq 'Stopped' -and $before[$name] -eq ('Running / '+$svc.StartType)) {
                    Start-Service -Name $name -ErrorAction Stop
                }
                if ((Get-Service -Name $name).Status -ne 'Running') { $failed+=$name }
            } catch { $failed+=$name }
        }
        if ($failed.Count) { throw ('Service restart incomplete: '+($failed -join ', ')) }
    }
}
try {
    Invoke-Operation
    if ($restart) { exit 3 }
    exit 0
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    $restartFailed=$_.Exception.Message -like 'Service restart incomplete:*'
    if ($op -eq 'Cache' -and $script:cleared -gt 0) {
        Write-Host ('Files removed / عدد الملفات المحذوفة: '+$script:cleared)
    }
    Read-Host 'Press Enter / اضغط Enter'
    if ($restartFailed) { exit 6 }
    if ($op -eq 'Cache' -and $script:cleared -gt 0) { exit 7 }
    exit 1
}

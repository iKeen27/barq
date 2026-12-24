#requires -Version 5.1
# Standard-user inspection only. The elevated operation separately validates its own fixed list.
function Get-UpdateFields($record) {
    $path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    if ($record.mode -isnot [string] -or $record.items -isnot [array]) { throw 'Invalid profile' }
    $expected=switch -CaseSensitive ($record.mode) {
        'Disable' { @{NoAutoUpdate='1'} }
        'Defer' { @{DeferFeatureUpdates='1';DeferFeatureUpdatesPeriodInDays='365';DeferQualityUpdates='1';DeferQualityUpdatesPeriodInDays='4';ExcludeWUDriversInQualityUpdate='1';NoAutoUpdate='0';AUOptions='3'} }
        default { throw 'Invalid profile' }
    }
    if ($record.items.Count -ne $expected.Count) { throw 'Incomplete record' }
    foreach ($field in ($expected.Keys | Sort-Object)) {
        $item=@($record.items | Where-Object name -CEQ $field)
        $location=if ($field -in 'NoAutoUpdate','AUOptions') { $path+'\AU' } else { $path }
        if ($item.Count -ne 1 -or $item[0].name -isnot [string] -or $item[0].before -isnot [string] -or
            $item[0].after -isnot [string] -or $item[0].path -isnot [string] -or
            $item[0].before -cne 'absent' -or $item[0].after -cne $expected[$field] -or
            $item[0].path -cne $location) { throw 'Invalid policy' }
        @{path=$location;name=$field;value=$expected[$field]}
    }
}

function Resolve-UpdateProfile($saved,$values) {
    if ($null -eq $saved) {
        if ($values.Count) { return 'External' }
        return 'None'
    }
    try {
        $record=$saved | ConvertFrom-Json
        if ($record -is [array]) { return 'Invalid' }
        $fields=@(Get-UpdateFields $record)
    } catch { return 'Invalid' }
    $missing=0
    foreach ($field in $fields) {
        $key=$field.path+'\'+$field.name
        if (!$values.ContainsKey($key)) { $missing++; continue }
        if ($values[$key] -cne $field.value) { return 'Conflict' }
    }
    if ($values.Count -gt ($fields.Count-$missing)) { return 'Additional' }
    if ($missing) { return 'Partial' }
    return $record.mode
}

function Read-UpdateProfile {
    $machine=[Microsoft.Win32.Registry]::LocalMachine
    $policy='SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $saved=$null
    $values=@{}
    try {
        $key=$machine.OpenSubKey('SOFTWARE\Barq\SystemRecovery')
        try {
            if ($key -and $key.GetValueNames() -contains 'Updates') {
                if ($key.GetValueKind('Updates') -ne 'String') { return 'Invalid' }
                $saved=$key.GetValue('Updates')
                if (!$saved -or $saved.Length -gt 16384) { return 'Invalid' }
            }
        } finally { if ($key) { $key.Dispose() } }
        foreach ($path in $policy,($policy+'\AU')) {
            $key=$machine.OpenSubKey($path)
            try {
                if (!$key) { continue }
                foreach ($name in $key.GetValueNames()) {
                    $id='HKLM:\'+$path+'\'+$name
                    $values[$id]=if ($key.GetValueKind($name) -eq 'DWord') { [string]$key.GetValue($name) } else { 'OtherType' }
                }
            } finally { if ($key) { $key.Dispose() } }
        }
        Resolve-UpdateProfile $saved $values
    } catch { 'Unknown' }
}

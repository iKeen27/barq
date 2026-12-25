#requires -Version 5.1
# One switch for Windows Update. The host embeds this same file and runs it elevated to change the mode,
# so it must stay free of double quotes and must never load another file.
param(
    [ValidateSet('Inspect','Set')][string]$Action = 'Inspect',
    [ValidateSet('On','Safe','Off','Original')][string]$To,
    [string]$Expected
)
$ErrorActionPreference = 'Stop'
$wu = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$au = $wu + '\AU'
$ux = 'SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
$services = 'SYSTEM\CurrentControlSet\Services'
$recordKey = 'SOFTWARE\Barq\SystemRecovery'
$undoFile = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Barq Recovery\UpdateMode.reg'
$machine = [Microsoft.Win32.Registry]::LocalMachine
$quote = [string][char]34
# Everything that decides whether an update may arrive. Nothing outside this list is ever touched.
$fields = @(
    ($wu+'|DeferFeatureUpdates'),($wu+'|DeferFeatureUpdatesPeriodInDays'),($wu+'|DeferQualityUpdates'),($wu+'|DeferQualityUpdatesPeriodInDays')
    ($wu+'|ExcludeWUDriversInQualityUpdate'),($wu+'|TargetReleaseVersion'),($wu+'|TargetReleaseVersionInfo'),($wu+'|ProductVersion')
    ($wu+'|DisableWindowsUpdateAccess'),($wu+'|SetDisableUXWUAccess'),($wu+'|DoNotConnectToWindowsUpdateInternetLocations')
    ($wu+'|PauseFeatureUpdatesStartTime'),($wu+'|PauseQualityUpdatesStartTime')
    ($au+'|NoAutoUpdate'),($au+'|AUOptions')
    ($ux+'|PauseUpdatesStartTime'),($ux+'|PauseUpdatesExpiryTime'),($ux+'|PauseFeatureUpdatesStartTime'),($ux+'|PauseFeatureUpdatesEndTime')
    ($ux+'|PauseQualityUpdatesStartTime'),($ux+'|PauseQualityUpdatesEndTime')
    ($services+'\wuauserv|Start'),($services+'\UsoSvc|Start')
)
$safe = @{ DeferFeatureUpdates=1; DeferFeatureUpdatesPeriodInDays=365; DeferQualityUpdates=1; DeferQualityUpdatesPeriodInDays=4; ExcludeWUDriversInQualityUpdate=1 }
$now = [DateTime]::UtcNow
$stamp = 'yyyy-MM-ddTHH:mm:ssZ'

function Read-Value($Path,$Name) {
    $key = $machine.OpenSubKey($Path)
    if (!$key) { return 'absent' }
    try {
        if ($key.GetValueNames() -notcontains $Name) { return 'absent' }
        $kind = [string]$key.GetValueKind($Name)
        if ($kind -notin 'DWord','String') { return 'unsupported' }
        $kind + ':' + [string]$key.GetValue($Name)
    } finally { $key.Dispose() }
}
function Write-Value($Path,$Name,$State) {
    $key = $machine.CreateSubKey($Path)
    try {
        if ($State -ceq 'absent') { $key.DeleteValue($Name,$false) }
        else {
            $kind,$data = $State.Split(':',2)
            $key.SetValue($Name,$(if ($kind -eq 'DWord') { [int]$data } else { $data }),$kind)
        }
    } finally { $key.Dispose() }
    if ((Read-Value $Path $Name) -cne $State) { throw 'Verification failed' }
}
function Get-Default($Path,$Name,$Before) {
    if ($Path.StartsWith($services)) {
        if ($Before -cne 'DWord:4') { return $Before }
        return $(if ($Path.EndsWith('wuauserv')) { 'DWord:3' } else { 'DWord:2' })
    }
    # A zero already means the default. Mode 4 installs by itself and may belong to the restart tweak.
    if ($Before -ceq 'DWord:0' -or ($Name -eq 'AUOptions' -and $Before -ceq 'DWord:4')) { return $Before }
    'absent'
}
function Get-Target($Mode,$Path,$Name,$Before) {
    if ($Mode -eq 'Off') {
        if ($Name -eq 'NoAutoUpdate') { return 'DWord:1' }
        if ($Path -ceq $ux) { return 'String:' + $(if ($Name -like '*StartTime') { $now } else { $now.AddYears(100) }).ToString($stamp,[Globalization.CultureInfo]::InvariantCulture) }
        return $Before
    }
    if ($Mode -eq 'Safe') {
        if ($safe.ContainsKey($Name)) { return 'DWord:' + $safe[$Name] }
        # A pinned version and the way Windows asks stay as the user left them.
        if ($Name -like 'TargetRelease*' -or $Name -eq 'ProductVersion' -or ($Name -eq 'AUOptions' -and $Before -match '^DWord:[234]$')) { return $Before }
    }
    Get-Default $Path $Name $Before
}
function Read-Record {
    $text = Read-Value $recordKey UpdateMode
    if ($text -ceq 'absent') { return $null }
    if (!$text.StartsWith('String:') -or $text.Length -gt 16384) { throw 'Invalid recovery record' }
    $record = $text.Substring(7) | ConvertFrom-Json
    if ($record.schema -ne 1 -or $record.mode -cnotin 'On','Safe','Off' -or !@($record.items).Count) { throw 'Invalid recovery record' }
    foreach ($item in $record.items) {
        if (($item.path + '|' + $item.name) -cnotin $fields -or $item.original -notmatch '^(absent$|DWord:-?\d+$|String:[^\r\n]*$)' -or
            $item.applied -notmatch '^(absent$|DWord:-?\d+$|String:[^\r\n]*$)') { throw 'Invalid recovery record' }
    }
    $record
}
function Get-Block($Values) {
    if ($Values -contains 'unsupported') { return 'Unsupported' }
    if ((Read-Value $recordKey Updates) -cne 'absent') { return 'Legacy' }
    if ((Read-Value $au UseWUServer) -ceq 'DWord:1') { return 'Managed' }
    foreach ($path in 'SOFTWARE\Microsoft\PolicyManager\current\device\Update','SOFTWARE\Microsoft\Provisioning\OMADM\Accounts') {
        $key = $machine.OpenSubKey($path)
        if ($key) { try { if ($key.ValueCount -or $key.SubKeyCount) { return 'Managed' } } finally { $key.Dispose() } }
    }
    if ((Get-CimInstance Win32_ComputerSystem -Property PartOfDomain).PartOfDomain) { return 'Managed' }
}
function Read-Rows {
    foreach ($field in $fields) { $path,$name = $field.Split('|'); [pscustomobject]@{path=$path;name=$name;before=(Read-Value $path $name)} }
}
function Get-Token($Rows) {
    $serial = (@($Rows | ForEach-Object { $_.path+'|'+$_.name+'|'+$_.before }) + (Read-Value $recordKey UpdateMode)) -join [Environment]::NewLine
    $hash = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($serial))).Replace('-','') } finally { $hash.Dispose() }
}
function Get-Plan($Mode,$Rows,$Record) {
    foreach ($row in $Rows) {
        $after = if ($Mode -eq 'Original') {
            # A value that something else changed after Barq belongs to that change and stays.
            $item = $Record.items | Where-Object { $_.path -ceq $row.path -and $_.name -ceq $row.name }
            if ($item -and $row.before -ceq $item.applied) { $item.original } else { $row.before }
        } else { Get-Target $Mode $row.path $row.name $row.before }
        if ($after -cne $row.before) { [pscustomobject]@{path=$row.path;name=$row.name;before=$row.before;after=$after} }
    }
}

$rows = @(Read-Rows)
$record = try { Read-Record } catch { 'Invalid' }
$token = Get-Token $rows
$block = if ($record -is [string]) { 'Record' } else { Get-Block @($rows.before) }
$homeEdition = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID -like 'Core*'

if ($Action -eq 'Inspect') {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $value = @{}
    foreach ($row in $rows) { $value[$row.path+'|'+$row.name] = $row.before }
    $until = $null
    foreach ($name in 'PauseUpdatesExpiryTime','PauseQualityUpdatesEndTime') {
        $date = [DateTime]::MinValue
        if (!$until -and [DateTime]::TryParse($value[$ux+'|'+$name].Replace('String:',''),[Globalization.CultureInfo]::InvariantCulture,'AdjustToUniversal,AssumeUniversal',[ref]$date) -and $date -gt $now) { $until = $date }
    }
    $policyOff = $value[$au+'|NoAutoUpdate'] -ceq 'DWord:1' -or $value[$au+'|AUOptions'] -ceq 'DWord:1' -or $value[$wu+'|DisableWindowsUpdateAccess'] -ceq 'DWord:1' -or
        $value[$services+'\wuauserv|Start'] -ceq 'DWord:4' -or $value[$services+'\UsoSvc|Start'] -ceq 'DWord:4'
    $defer = @($safe.Keys | Where-Object { $_ -like '*InDays' -and $value[$wu+'|'+$_] -match '^DWord:[1-9]' })
    $mode = if ($policyOff -or ($until -and $until -gt $now.AddDays(365))) { 'Off' } elseif ($until) { 'Paused' }
        elseif (!@($safe.Keys | Where-Object { $value[$wu+'|'+$_] -cne ('DWord:'+$safe[$_]) }).Count) { 'Safe' }
        elseif ($defer.Count) { 'Delayed' } elseif ($value[$au+'|AUOptions'] -ceq 'DWord:2') { 'Ask' } else { 'On' }
    $changes = [ordered]@{}
    foreach ($name in 'On','Safe','Off','Original') {
        $changes[$name] = @(if (!$block -and ($name -ne 'Original' -or $record)) { Get-Plan $name $rows $record })
    }
    ConvertTo-Json -Compress -Depth 5 -InputObject @{
        mode=$mode; token=$token; block=$(if ($block) { $block } else { $null }); home=[bool]$homeEdition
        until=$(if ($until) { $until.ToString('o') } else { $null }); policy=[bool]$policyOff
        pinned=$(if ($value[$wu+'|TargetReleaseVersion'] -ceq 'DWord:1' -and $value[$wu+'|TargetReleaseVersionInfo'] -like 'String:*') { $value[$wu+'|TargetReleaseVersionInfo'].Substring(7) } else { $null })
        barq=$(if ($record -and !$block) { $record.mode } else { $null }); changes=$changes; undo=$undoFile
    }
    return
}

try {
    if (!$To -or $Expected -cne $token) { throw 'State changed since the preview' }
    if ($block) { throw ('Blocked: ' + $block) }
    if ($To -eq 'Safe' -and $homeEdition) { throw 'Windows Home ignores these policies' }
    if ($To -eq 'Original' -and !$record) { throw 'No saved state' }
    $plan = @(Get-Plan $To $rows $record)
    $saved = Read-Value $recordKey UpdateMode
    $undo = @('Windows Registry Editor Version 5.00','','; Barq undo: Windows Update')
    $items = @(if ($To -ne 'Original') {
        foreach ($row in $rows) {
            $change = $plan | Where-Object { $_.path -ceq $row.path -and $_.name -ceq $row.name }
            $applied = if ($change) { $change.after } else { $row.before }
            $old = $record.items | Where-Object { $_.path -ceq $row.path -and $_.name -ceq $row.name }
            # Keep the first original across switches, unless something else changed the value since.
            $original = if ($old -and $old.applied -ceq $row.before) { $old.original } else { $row.before }
            if ($original -ceq $applied) { continue }
            $kind,$data = $original.Split(':',2)
            $text = switch ($kind) { 'absent' { '-' } 'DWord' { 'dword:{0:x8}' -f [int]$data } default { $quote + $data.Replace('\','\\').Replace($quote,'\'+$quote) + $quote } }
            $undo += '', ('[HKEY_LOCAL_MACHINE\' + $row.path + ']'), ($quote + $row.name + $quote + '=' + $text)
            [pscustomobject]@{path=$row.path;name=$row.name;original=$original;applied=$applied}
        }
    })
    $undo += '', ('[HKEY_LOCAL_MACHINE\' + $recordKey + ']'), ($quote + 'UpdateMode' + $quote + '=-'), ''
    if ($items.Count) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $undoFile))
        [IO.File]::WriteAllText($undoFile,($undo -join [Environment]::NewLine),[Text.Encoding]::Unicode)
        Write-Value $recordKey UpdateMode ('String:' + (ConvertTo-Json -Compress -Depth 4 -InputObject @{schema=1;mode=$To;time=$now.ToString('s');items=$items}))
        $null = Read-Record
    }
    $written = @()
    try {
        foreach ($row in $plan) {
            if ((Read-Value $row.path $row.name) -cne $row.before) { throw 'External change detected' }
            $written += $row
            Write-Value $row.path $row.name $row.after
        }
    } catch {
        foreach ($row in $written) { try { Write-Value $row.path $row.name $row.before } catch { $null = $_ } }
        Write-Value $recordKey UpdateMode $saved
        if ($saved -ceq 'absent') { [IO.File]::Delete($undoFile) }
        throw
    }
    if (!$items.Count) {
        Write-Value $recordKey UpdateMode 'absent'
        [IO.File]::Delete($undoFile)
    }
    # The services read these values when they start. An installation that is already running is left alone.
    if (!(Get-Process TiWorker -ErrorAction SilentlyContinue)) {
        try { Stop-Service UsoSvc,wuauserv -Force -ErrorAction Stop } catch { $null = $_ }
        if ($To -ne 'Off') { try { Start-Service UsoSvc -ErrorAction Stop } catch { $null = $_ } }
    }
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}

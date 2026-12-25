# Reads and switches the programs that start with Windows, the same way Task Manager does. The entry itself is never removed.
# The host embeds this same file and runs it elevated for the Machine scope, so it must stay free of double quotes.
# Before the first change the original approval value is saved, and turning the entry back returns exactly that value.
param(
    [ValidateSet('List','Set')][string]$Action = 'List',
    [ValidateSet('Account','Machine')][string]$Scope = 'Account',
    [string]$Id,
    [ValidateSet('','On','Off')][string]$To = '',
    [string]$Expected
)
$ErrorActionPreference = 'Stop'
$run = 'Software\Microsoft\Windows\CurrentVersion\Run'
$approved = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\'
$packages = 'Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
$records = 'SOFTWARE\Barq\Startup'
$user = [Microsoft.Win32.Registry]::CurrentUser
# The host is a 64-bit process, but the 32-bit list still lives under its own key.
$device = [Microsoft.Win32.Registry]::LocalMachine
$sources = @(
    @{key='UserRun';scope='Account';hive=$user;run=$run;approved=$approved+'Run'}
    @{key='UserFolder';scope='Account';hive=$user;folder=[Environment]::GetFolderPath('Startup');approved=$approved+'StartupFolder'}
    @{key='DeviceRun';scope='Machine';hive=$device;run=$run;approved=$approved+'Run'}
    @{key='DeviceRun32';scope='Machine';hive=$device;run='SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run';approved=$approved+'Run32'}
    @{key='DeviceFolder';scope='Machine';hive=$device;folder=[Environment]::GetFolderPath('CommonStartup');approved=$approved+'StartupFolder'}
)

function Get-EntryId($source,$name) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source + '|' + $name))).Replace('-','').Substring(0,24) } finally { $sha.Dispose() }
}
function Read-Approval($entry) {
    $key = $entry.hive.OpenSubKey($entry.approved)
    if (!$key) { return 'absent' }
    try {
        if ($entry.package) {
            # Three numbers belong together for a Store app. A missing one is part of the original state.
            return (@('State','LastDisabledTime','UserEnabledStartupOnce') | ForEach-Object {
                if ($key.GetValueNames() -notcontains $_) { 'absent' } elseif ($key.GetValueKind($_) -ne 'DWord') { throw 'Unexpected type' } else { [string]$key.GetValue($_) }
            }) -join ','
        }
        if ($key.GetValueNames() -notcontains $entry.name) { return 'absent' }
        if ($key.GetValueKind($entry.name) -ne 'Binary') { throw 'Unexpected type' }
        [BitConverter]::ToString($key.GetValue($entry.name)).Replace('-','')
    } finally { $key.Dispose() }
}
function Write-Approval($entry,$value) {
    $key = $entry.hive.CreateSubKey($entry.approved)
    try {
        if ($entry.package) {
            $parts = $value.Split(',')
            $names = 'State','LastDisabledTime','UserEnabledStartupOnce'
            for ($i=0; $i -lt 3; $i++) {
                if ($parts[$i] -eq 'absent') { $key.DeleteValue($names[$i],$false) } else { $key.SetValue($names[$i],[int]$parts[$i],'DWord') }
            }
        } elseif ($value -eq 'absent') { $key.DeleteValue($entry.name,$false) }
        else {
            $bytes = [byte[]]@(for ($i=0; $i -lt $value.Length; $i+=2) { [Convert]::ToByte($value.Substring($i,2),16) })
            $key.SetValue($entry.name,$bytes,'Binary')
        }
    } finally { $key.Dispose() }
    if ((Read-Approval $entry) -cne $value) { throw 'Verification failed' }
}
# Windows treats an odd first byte as off. A missing value means the entry was never switched off.
function Test-On($entry,$value) {
    if ($entry.package) { return $value.Split(',')[0] -in '2','4' }
    $value -eq 'absent' -or ([Convert]::ToByte($value.Substring(0,2),16) % 2) -eq 0
}
function Read-Record($entry) {
    $key = $entry.hive.OpenSubKey($records)
    if (!$key) { return }
    try { $text = $key.GetValue($entry.id) } finally { $key.Dispose() }
    if ($text -is [string]) { $text | ConvertFrom-Json }
}
function Write-Record($entry,$data) {
    $key = $entry.hive.CreateSubKey($records)
    try { if ($data) { $key.SetValue($entry.id,(ConvertTo-Json $data -Compress),'String') } else { $key.DeleteValue($entry.id,$false) } } finally { $key.Dispose() }
}
function Get-Entries($wanted) {
    foreach ($source in $sources) {
        if ($wanted -and $source.scope -ne $wanted) { continue }
        $found = @()
        if ($source.run) {
            $key = $source.hive.OpenSubKey($source.run)
            if ($key) { $found = @($key.GetValueNames() | Where-Object { $_ } | ForEach-Object { @{name=$_;command=[string]$key.GetValue($_)} }); $key.Dispose() }
        } elseif ($source.folder -and [IO.Directory]::Exists($source.folder)) {
            $found = @(Get-ChildItem -LiteralPath $source.folder -File -Force | Where-Object Name -ne 'desktop.ini' | ForEach-Object { @{name=$_.Name;command=$_.FullName} })
        }
        foreach ($item in $found) {
            @{id=Get-EntryId $source.key $item.name;source=$source.key;scope=$source.scope;hive=$source.hive;approved=$source.approved;name=$item.name;command=$item.command}
        }
    }
    if ($wanted -eq 'Machine') { return }
    $root = $user.OpenSubKey($packages)
    if (!$root) { return }
    foreach ($family in $root.GetSubKeyNames()) {
        $folder = $root.OpenSubKey($family)
        foreach ($task in $folder.GetSubKeyNames()) {
            $key = $folder.OpenSubKey($task)
            if ($key.GetValueNames() -contains 'State') {
                $path = $family + '\' + $task
                @{id=Get-EntryId 'Store' $path;source='Store';scope='Account';hive=$user;approved=$packages+'\'+$path;name=$task;family=$family;package=$true;command=$family}
            }
            $key.Dispose()
        }
        $folder.Dispose()
    }
    $root.Dispose()
}

if ($Action -eq 'Set') {
    if ($Id -cnotmatch '^[A-F0-9]{24}$' -or !$To) { throw 'Invalid request' }
    $entry = @(Get-Entries $Scope | Where-Object { $_.id -ceq $Id })
    if ($entry.Count -ne 1) { throw 'Missing entry' }
    $entry = $entry[0]
    $now = Read-Approval $entry
    if ($now -cne $Expected) { throw 'External change detected' }
    if ($entry.package -and $now.Split(',')[0] -in '3','4') { throw 'Managed by policy' }
    $turnOn = $To -eq 'On'
    if ((Test-On $entry $now) -ne $turnOn) {
        $record = Read-Record $entry
        if ($record -and $record.after -ceq $now -and (Test-On $entry $record.before) -eq $turnOn) {
            Write-Approval $entry $record.before
            Write-Record $entry $null
        } else {
            $stamp = [DateTime]::UtcNow
            $next = if ($entry.package) {
                $parts = $now.Split(',')
                if ($turnOn) { '2,' + $parts[1] + ',1' } else { '1,' + [int][DateTimeOffset]::new($stamp).ToUnixTimeSeconds() + ',' + $parts[2] }
            } elseif ($turnOn) { '02' + '00' * 11 }
            else { '03000000' + [BitConverter]::ToString([BitConverter]::GetBytes($stamp.ToFileTimeUtc())).Replace('-','') }
            Write-Record $entry @{before=$now;after=$next;name=$entry.name;source=$entry.source}
            if ((Read-Record $entry).before -cne $now) { throw 'Backup verification failed' }
            try { Write-Approval $entry $next }
            catch {
                Write-Approval $entry $now
                Write-Record $entry $null
                throw
            }
        }
    }
    if ($Scope -eq 'Machine') { exit 0 }
    ConvertTo-Json @{id=$Id;on=Test-On $entry (Read-Approval $entry)} -Compress
    exit 0
}

# Everything below only fills the list: friendly name, publisher and the program's own picture.
Add-Type -AssemblyName System.Drawing
function Get-Program($command) {
    if ($command -match '\.lnk$' -and [IO.File]::Exists($command)) { return (New-Object -ComObject WScript.Shell).CreateShortcut($command).TargetPath }
    $text = [Environment]::ExpandEnvironmentVariables($command).Trim()
    $quote = [string][char]34
    if ($text.StartsWith($quote)) { return $text.Substring(1).Split($quote)[0] }
    if ($text -match '(?i)^(.+?\.exe)(\s|,|$)') { return $Matches[1] }
    $text
}
function ConvertTo-Picture($image) {
    $stream = [IO.MemoryStream]::new()
    try { $image.Save($stream,[Drawing.Imaging.ImageFormat]::Png); [Convert]::ToBase64String($stream.ToArray()) } finally { $stream.Dispose() }
}
$store = @{}
$entries = @(Get-Entries)
if (@($entries | Where-Object { $_.package }).Count) {
    try { foreach ($package in Get-AppxPackage) { $store[$package.PackageFamilyName] = $package } } catch { $null = $_ }
}
$rows = @(foreach ($entry in $entries) {
    $title = $entry.name; $publisher = $null; $picture = $null; $program = $null; $missing = $false; $locked = $false
    try { $value = Read-Approval $entry } catch { continue }
    if ($entry.package) {
        $package = $store[$entry.family]
        # Windows keeps the switch of a Store app after the app is removed.
        if (!$package) { continue }
        $title = $package.Name.Split('.')[-1]
        $program = $package.InstallLocation
        try {
            $manifest = [xml][IO.File]::ReadAllText((Join-Path $program 'AppxManifest.xml'))
            $shown = [string]$manifest.Package.Properties.DisplayName
            if ($shown -and $shown -notlike 'ms-resource:*') { $title = $shown }
            $shown = [string]$manifest.Package.Properties.PublisherDisplayName
            if ($shown -and $shown -notlike 'ms-resource:*') { $publisher = $shown }
            $logo = Join-Path $program ([string]$manifest.Package.Properties.Logo)
            $file = Get-ChildItem -Path ([Management.Automation.WildcardPattern]::Escape((Split-Path $logo)) + '\' + [IO.Path]::GetFileNameWithoutExtension($logo) + '*.png') -ErrorAction SilentlyContinue |
                Where-Object Name -NotMatch 'contrast' | Sort-Object Length | Select-Object -First 1
            if ($file -and $file.Length -lt 60000) { $picture = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.FullName)) }
        } catch { $null = $_ }
        $locked = $value.Split(',')[0] -in '3','4'
    } else {
        $program = Get-Program $entry.command
        if ($entry.source -like '*Folder') { $title = [IO.Path]::GetFileNameWithoutExtension($entry.name) }
        if ($program -and [IO.File]::Exists($program)) {
            $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($program)
            $publisher = $info.CompanyName
            try { $icon = [Drawing.Icon]::ExtractAssociatedIcon($program); $bitmap = $icon.ToBitmap(); $picture = ConvertTo-Picture $bitmap; $bitmap.Dispose(); $icon.Dispose() } catch { $null = $_ }
        } elseif ($program -match '^[A-Za-z]:\\') { $missing = $true }
    }
    $record = try { Read-Record $entry } catch { $null }
    [ordered]@{id=$entry.id;name=$entry.name;title=$title;publisher=$publisher;program=$program;source=$entry.source;scope=$entry.scope
        on=Test-On $entry $value;value=$value;changed=[bool]($record -and $record.after -ceq $value);missing=$missing;locked=$locked;picture=$picture}
})
ConvertTo-Json -InputObject @{items=$rows} -Depth 4 -Compress

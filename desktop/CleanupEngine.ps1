# Finds and removes rebuildable files. The host embeds this same file and runs it elevated for the Machine scope,
# so it must stay free of double quotes and must never load another file.
# Every location is written here. Nothing outside these folders is read or removed, and links are never followed.
param(
    [ValidateSet('Scan','Clean')][string]$Action = 'Scan',
    [ValidateSet('Account','Machine')][string]$Scope = 'Account',
    [string]$Items,
    [string]$Ticket,
    [string]$Base
)
$ErrorActionPreference = 'Stop'
$days = 7
$link = [IO.FileAttributes]::ReparsePoint
$system = [Environment]::SystemDirectory
$windows = Split-Path $system
if ($Base) {
    # A test tree stands in for the account folders. The elevated scope never accepts one.
    if ($Scope -eq 'Machine') { throw 'Invalid base' }
    $local = Join-Path $Base 'Local'; $roaming = Join-Path $Base 'Roaming'; $low = Join-Path $Base 'LocalLow'
} else {
    $local = [Environment]::GetFolderPath('LocalApplicationData'); $roaming = [Environment]::GetFolderPath('ApplicationData')
    $low = Join-Path (Split-Path $local) 'LocalLow'
}

# True only when the folder and everything between it and its trusted parent are real folders.
function Test-PlainPath($parent,$path) {
    $at = $path
    while ($at.Length -gt $parent.Length) {
        if (![IO.Directory]::Exists($at) -or ([IO.File]::GetAttributes($at) -band $link)) { return $false }
        $at = Split-Path $at
    }
    $at -eq $parent.TrimEnd('\')
}
function Get-Roots($parent,$names) { foreach ($name in $names) { $path = Join-Path $parent $name; if (Test-PlainPath $parent $path) { $path } } }
function Get-ChromiumRoots($folder) {
    $data = Join-Path $local $folder
    if (!(Test-PlainPath $local $data)) { return }
    Get-Roots $data @('ShaderCache','GrShaderCache','GraphiteDawnCache')
    foreach ($profile in Get-ChildItem -LiteralPath $data -Directory -Force | Where-Object Name -Match '^(Default|Guest Profile|Profile \d+)$') {
        Get-Roots $data (@('Cache','Code Cache','GPUCache','DawnGraphiteCache','DawnWebGPUCache') | ForEach-Object { $profile.Name + '\' + $_ })
    }
}
function Get-FirefoxRoots {
    $data = Join-Path $local 'Mozilla\Firefox\Profiles'
    if (!(Test-PlainPath $local $data)) { return }
    foreach ($profile in Get-ChildItem -LiteralPath $data -Directory -Force) { Get-Roots $data @($profile.Name + '\cache2') }
}
function Get-BinRoots {
    if ($Base) { return Get-Roots $Base @('Bin') }
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -eq 'Fixed' -and $drive.IsReady) { Get-Roots $drive.Name @('$Recycle.Bin\' + $sid) }
    }
}
$account = [ordered]@{
    Temp = @{roots={ Get-Roots $local @('Temp') };aged=$true}
    Edge = @{roots={ Get-ChromiumRoots 'Microsoft\Edge\User Data' };app='msedge'}
    Chrome = @{roots={ Get-ChromiumRoots 'Google\Chrome\User Data' };app='chrome'}
    Brave = @{roots={ Get-ChromiumRoots 'BraveSoftware\Brave-Browser\User Data' };app='brave'}
    Firefox = @{roots={ Get-FirefoxRoots };app='firefox'}
    Discord = @{roots={ foreach ($name in 'discord','discordptb','discordcanary') { Get-Roots $roaming @(($name+'\Cache'),($name+'\Code Cache'),($name+'\GPUCache')) } };app='Discord,DiscordPTB,DiscordCanary'}
    Teams = @{roots={ Get-Roots $local @('Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams') };app='ms-teams'}
    Spotify = @{roots={ Get-Roots $local @('Spotify\Storage') };app='Spotify'}
    Shaders = @{roots={
        Get-Roots $local @('D3DSCache','NVIDIA\DXCache','NVIDIA\GLCache','AMD\DxCache','AMD\DxcCache','AMD\GLCache','AMD\VkCache','Intel\ShaderCache')
        Get-Roots $low @('NVIDIA\PerDriverVersion\DXCache','Intel\ShaderCache')
    }}
    CrashDumps = @{roots={ Get-Roots $local @('CrashDumps','Microsoft\Windows\WER\ReportArchive','Microsoft\Windows\WER\ReportQueue') }}
    RecycleBin = @{roots={ Get-BinRoots }}
}
# Windows does not let an ordinary process measure these, so they are measured while they are removed.
$machine = [ordered]@{
    WindowsTemp = @{roots={ Get-Roots $windows @('Temp') };aged=$true}
    Delivery = @{roots={}}
    SystemDumps = @{roots={
        Get-Roots $windows @('Minidump')
        Get-Roots ([Environment]::GetFolderPath('CommonApplicationData')) @('Microsoft\Windows\WER\ReportArchive','Microsoft\Windows\WER\ReportQueue')
    };files=@($windows + '\MEMORY.DMP')}
    Components = @{roots={}}
}
$targets = if ($Scope -eq 'Machine') { $machine } else { $account }

# Other accounts can create folders in the shared Windows Temp folder. The elevated run only enters folders that
# an administrator or Windows owns, so nobody can swap one for a link while it works.
function Test-TrustedOwner($path) {
    if ($Scope -ne 'Machine') { return $true }
    try { $owner = [IO.Directory]::GetAccessControl($path,'Owner').GetOwner([Security.Principal.SecurityIdentifier]).Value } catch { return $false }
    $owner -in 'S-1-5-18','S-1-5-32-544' -or $owner -like 'S-1-5-80-*'
}
function New-Tally { @{files=0L;bytes=0L;kept=0L;skipped=0L;largest=[Collections.Generic.List[object]]::new()} }
function Add-Large($tally,$file) {
    $list = $tally.largest
    if ($list.Count -eq 5 -and $file.Length -le $list[4].bytes) { return }
    $at = 0
    while ($at -lt $list.Count -and $list[$at].bytes -ge $file.Length) { $at++ }
    $list.Insert($at,@{path=$file.FullName;bytes=$file.Length})
    if ($list.Count -gt 5) { $list.RemoveAt(5) }
}
function Invoke-File($file,$target,$tally,$remove) {
    # An installer keeps the original write time of the files it unpacks, so both dates must be old.
    if ($target.aged -and ($file.LastWriteTimeUtc -gt $limit -or $file.CreationTimeUtc -gt $limit)) { $tally.kept++; return }
    $size = $file.Length
    if ($remove) {
        try {
            if ($file.IsReadOnly) { $file.IsReadOnly = $false }
            $file.Delete()
        } catch { $tally.skipped++; return }
    } else { Add-Large $tally $file }
    $tally.files++
    $tally.bytes += $size
}
function Invoke-Folder($path,$target,$tally,$remove) {
    $folder = [IO.DirectoryInfo]::new($path)
    if (($folder.Attributes -band $link) -or !(Test-TrustedOwner $path)) { $tally.skipped++; return }
    try { $entries = $folder.GetFileSystemInfos() } catch { $tally.skipped++; return }
    foreach ($entry in $entries) {
        if ($entry.Attributes -band $link) { $tally.kept++; continue }
        if ($entry -is [IO.FileInfo]) { Invoke-File $entry $target $tally $remove; continue }
        # Remote PowerShell sessions keep modules here, and Barq itself may be running from an unpacked ZIP.
        if ($target.aged -and ($entry.Name -like 'remoteIpMoProxy_*' -or ($PSScriptRoot -and ($PSScriptRoot + '\').StartsWith($entry.FullName + '\',[StringComparison]::OrdinalIgnoreCase)))) { $tally.kept++; continue }
        Invoke-Folder $entry.FullName $target $tally $remove
        if ($remove -and (!$target.aged -or $entry.LastWriteTimeUtc -le $limit)) {
            # Only an empty folder can be removed this way.
            try { [IO.Directory]::Delete($entry.FullName,$false) } catch { $null = $_ }
        }
    }
}
function Test-Running($target) {
    if (!$target.app -or $Base) { return $false }
    [bool](Get-Process -Name $target.app.Split(',') -ErrorAction SilentlyContinue)
}
function Invoke-Target($id,$remove) {
    $target = $targets[$id]
    $tally = New-Tally
    $roots = @(& $target.roots)
    $running = Test-Running $target
    $status = 'Ready'
    if ($remove -and $running) { $status = 'InUse' }
    elseif ($remove -and $id -eq 'RecycleBin' -and !$Base) {
        foreach ($root in $roots) { Invoke-Folder $root $target $tally $false }
        Clear-RecycleBin -Force -ErrorAction SilentlyContinue
        $left = New-Tally
        foreach ($root in Get-BinRoots) { Invoke-Folder $root $target $left $false }
        # An empty bin still holds a small desktop.ini on each drive.
        $tally.files = [Math]::Max(0,$tally.files - $left.files); $tally.bytes = [Math]::Max(0,$tally.bytes - $left.bytes)
        $status = 'Cleaned'
    } elseif ($remove -and $id -in 'Delivery','Components') {
        # Windows removes both through its own commands and reports no byte count, so the drive is measured instead.
        $drive = [IO.DriveInfo]::new($windows)
        $before = $drive.AvailableFreeSpace
        if ($id -eq 'Delivery') { Delete-DeliveryOptimizationCache -Force }
        else {
            & ($system + '\dism.exe') /Online /Cleanup-Image /StartComponentCleanup /Quiet | Out-Null
            if ($LASTEXITCODE -notin 0,3010) { throw ('DISM ' + $LASTEXITCODE) }
        }
        $tally.bytes = [Math]::Max(0,$drive.AvailableFreeSpace - $before)
        $status = 'Cleaned'
    } else {
        foreach ($root in $roots) { Invoke-Folder $root $target $tally $remove }
        foreach ($name in $target.files) {
            $file = [IO.FileInfo]::new($name)
            if ($file.Exists -and !($file.Attributes -band $link)) { Invoke-File $file $target $tally $remove }
        }
        if ($remove) { $status = 'Cleaned' }
    }
    [ordered]@{id=$id;status=$status;running=$running;roots=$roots;files=$tally.files;bytes=$tally.bytes;kept=$tally.kept;skipped=$tally.skipped;largest=$tally.largest.ToArray()}
}

$limit = [DateTime]::UtcNow.AddDays(-$days)
$ids = if ($Items) { $Items.Split(',') } elseif ($Action -eq 'Scan') { @($targets.Keys) } else { throw 'Nothing selected' }
foreach ($id in $ids) { if (!$targets.Contains($id)) { throw 'Unknown item' } }
$rows = @(foreach ($id in $ids) {
    try { Invoke-Target $id ($Action -eq 'Clean') } catch { [ordered]@{id=$id;status='Failed';running=$false;roots=@();files=0;bytes=0;kept=0;skipped=0;largest=@()} }
})
if ($Scope -eq 'Machine') {
    # The host reads this back. The ticket shows that the numbers belong to the run it started.
    if ($Ticket -cnotmatch '^[A-F0-9]{32}$') { throw 'Invalid ticket' }
    $key = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\Barq')
    foreach ($row in $rows) { $row.Remove('largest'); $row.Remove('roots') }
    $key.SetValue('LastCleanup',(ConvertTo-Json @{ticket=$Ticket;items=$rows} -Depth 4 -Compress),'String')
    $key.Dispose()
    exit 0
}
ConvertTo-Json -InputObject @{items=$rows} -Depth 5 -Compress

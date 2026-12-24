#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.Common.psm1')

function Initialize-BarqCleanup {
    if (!('Barq.CleanupFile' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'Barq.CleanupNative.cs') -ErrorAction Stop
    }
}

function Get-BarqDownloadsPath {
    Initialize-BarqCleanup
    [Barq.CleanupFile]::GetDownloadsPath()
}

function Resolve-BarqCleanupProtectedFolder([string]$Path) {
    Initialize-BarqCleanup
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -notmatch '^[a-z]:\\') { throw 'Cannot verify a non-local protected folder.' }
    try {
        $resolved = [Barq.CleanupFile]::ResolveFolderPath($full)
        if ($resolved -notmatch '^[a-z]:\\') { throw 'Cannot verify the canonical protected folder.' }
        return $resolved.TrimEnd('\')
    }
    catch {
        $cause = $_.Exception.GetBaseException()
        if ($cause -is [ComponentModel.Win32Exception] -and $cause.NativeErrorCode -in 2,3) { return $full.TrimEnd('\') }
        throw
    }
}

function Resolve-BarqCleanupRoot([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($full -notmatch '^[a-z]:\\[^:]+' -or !(Test-Path -LiteralPath $full -PathType Container)) {
        throw 'Cleanup requires an existing local directory.'
    }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full))
    if ($drive.DriveType -ne 'Fixed' -or $drive.DriveFormat -ne 'NTFS') { throw 'Cleanup requires a local NTFS volume.' }
    return $full
}

# Mail and archive programs open attachments from Temp, so edited work can be left there.
$script:DocumentTypes = '.doc','.docx','.docm','.rtf','.odt','.xls','.xlsx','.xlsm','.csv','.ods','.ppt','.pptx','.pptm','.odp',
    '.pdf','.psd','.ai','.pst','.ost','.msg','.eml','.kdbx'

function Assert-BarqCleanupPath([string]$Path, [string]$Root) {
    $full = [IO.Path]::GetFullPath($Path)
    $prefix = $Root + '\'
    if ($Path -ine $full -or !$full.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
        $full.Substring(2).Contains(':') -or [IO.Path]::GetExtension($full) -in $script:DocumentTypes) {
        throw 'OutsideApprovedScope'
    }
    $components = $full.Substring($prefix.Length) -split '\\'
    if ($components -match '^(?:\.|.*[ .]$|D3DSCache|DXCache|GLCache|ShaderCache|NVIDIA Corporation|Installer|Packages|WindowsUpdate|WinSxS|EpicGamesLauncher|Fortnite|OBS Studio|Setup|CrashDumps)$') {
        throw 'ExcludedPath'
    }
    # Walk upward as well as checking the opened leaf's normalized physical path.
    for ($dir = [IO.Path]::GetDirectoryName($full); $dir; $dir = [IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw 'ReparseAncestor' }
    }
    return $full
}

function New-BarqCleanupPlan([string]$Root, [int]$MinimumAgeDays) {
    Initialize-BarqCleanup
    $now = [datetime]::UtcNow
    $cutoff = $now.AddDays(-$MinimumAgeDays).Ticks
    $files = [Collections.Generic.List[object]]::new()
    $dirs = [Collections.Generic.Queue[string]]::new()
    $dirs.Enqueue($Root)
    $skipped = 0
    $scanned = 0
    $scanLimit = 10000
    $limitReached = $false
    # Visit shallow folders first so a large subtree cannot consume the entire preview.
    while ($dirs.Count -and $scanned -lt $scanLimit) {
        $dir = $dirs.Dequeue()
        try {
            if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { $skipped++; continue }
            foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($dir)) {
                if ($scanned -ge $scanLimit) { $limitReached = $true; break }
                $scanned++
                try {
                    $attr = [IO.File]::GetAttributes($entry)
                    if ($attr -band [IO.FileAttributes]::ReparsePoint) { $skipped++; continue }
                    if ($attr -band [IO.FileAttributes]::Directory) { $dirs.Enqueue($entry); continue }
                    if ([IO.Path]::GetExtension($entry) -in $script:DocumentTypes) { continue }
                    $full = Assert-BarqCleanupPath $entry $Root
                    $snapshot = [Barq.CleanupFile]::Inspect($full)
                    if ($snapshot.CreationTicks -ge $cutoff -or $snapshot.WriteTicks -ge $cutoff) { continue }
                    $files.Add([pscustomobject]@{
                        number=$files.Count + 1; path=$full; bytes=$snapshot.Length; identity=$snapshot.Identity
                        creationTicks=$snapshot.CreationTicks; writeTicks=$snapshot.WriteTicks
                    })
                } catch { $skipped++ }
            }
        } catch { $skipped++ }
    }
    $limitReached = $limitReached -or $dirs.Count -gt 0
    [pscustomobject]@{
        schemaVersion=1; kind='BarqCleanupPlan'; planId=[guid]::NewGuid().ToString('N')
        createdUtc=$now.ToString('o'); cutoffTicks=$cutoff; minimumAgeDays=$MinimumAgeDays
        root=$Root; sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        scanStatus=$(if ($limitReached -or $skipped) {'Partial'} else {'Complete'})
        scannedEntries=$scanned; scanLimitReached=$limitReached
        skippedEntries=$skipped; candidates=$files.ToArray()
    }
}

function Get-BarqCleanupPreviewStats($Plan,[string[]]$VisiblePaths) {
    $total = 0L
    foreach ($candidate in $Plan.candidates) { $total += $candidate.bytes }
    $visible = if ($PSBoundParameters.ContainsKey('VisiblePaths')) {
        $Plan.candidates | Where-Object path -CIn $VisiblePaths
    } else { $Plan.candidates }
    $sample = @($visible | Sort-Object @{Expression='bytes';Descending=$true},number |
        Select-Object -First 20 | ForEach-Object {
            [pscustomobject]@{relativePath=$_.path.Substring($Plan.root.Length + 1); logicalBytes=$_.bytes}
        })
    [pscustomobject]@{count=$Plan.candidates.Count; logicalBytes=[long]$total; sample=$sample}
}

function Write-BarqCleanupRecord($Value, [string]$Path, [switch]$IncludeHash) {
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $stream = [IO.FileStream]::new($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($Value | ConvertTo-Json -Depth 8))
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        [IO.File]::Move($temp,$Path)
        if ($IncludeHash) { Get-BarqCleanupPreviewHash $bytes }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Assert-BarqCleanupPlanFresh($Plan,[string]$Root,[string]$PlanId) {
    if ($plan.schemaVersion -ne 1 -or $plan.kind -cne 'BarqCleanupPlan' -or $plan.planId -cne $PlanId -or
        $plan.root -ine $Root -or $plan.sid -ne [Security.Principal.WindowsIdentity]::GetCurrent().User.Value) {
        throw 'Invalid cleanup plan.'
    }
    $created = [datetime]::Parse([string]$plan.createdUtc).ToUniversalTime()
    $now = [datetime]::UtcNow
    if ($created -lt $now.AddHours(-24) -or $created -gt $now -or $plan.minimumAgeDays -lt 14 -or
        $plan.minimumAgeDays -gt 365 -or $plan.cutoffTicks -ne $created.AddDays(-$plan.minimumAgeDays).Ticks) {
        throw 'Expired or invalid cleanup preview.'
    }
}

function Read-BarqCleanupPlan([string]$Path,[string]$Root,[string]$PlanId,[string]$PreviewHash) {
    if ([IO.FileInfo]::new($Path).Length -gt 8MB) { throw 'Cleanup plan is too large.' }
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($PreviewHash -and (Get-BarqCleanupPreviewHash $bytes) -ine $PreviewHash) { throw 'CleanupPreviewChanged' }
    $plan = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF) | ConvertFrom-Json
    Assert-BarqCleanupPlanFresh $plan $Root $PlanId
    return $plan
}

function Get-BarqCleanupPreviewHash([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','') }
    finally { $sha.Dispose() }
}

function Invoke-BarqCleanupCandidate($Candidate, [string]$Root, [long]$Cutoff) {
    Initialize-BarqCleanup
    try {
        $path = Assert-BarqCleanupPath $Candidate.path $Root
        [Barq.CleanupFile]::RemoveVerified($path,$Candidate.identity,$Candidate.bytes,
            $Candidate.creationTicks,$Candidate.writeTicks,$Cutoff)
        if (Test-Path -LiteralPath $path -ErrorAction Stop) { return 'RemovalUnverified' }
        return 'Removed'
    } catch {
        $e = $_.Exception.GetBaseException()
        if ($e -is [ComponentModel.Win32Exception]) {
            if ($e.NativeErrorCode -in 32,33) { return 'Locked' }
            if ($e.NativeErrorCode -in 2,3) { return 'Missing' }
            if ($e.NativeErrorCode -eq 5) { return 'AccessDenied' }
            return 'Unavailable'
        }
        if ($e -is [IO.FileNotFoundException]) { return 'Missing' }
        if ($e -is [UnauthorizedAccessException]) { return 'AccessDenied' }
        if ($e.Message -in 'OutsideApprovedScope','ExcludedPath','ReparseAncestor','ChangedSincePreview','ExcludedFile','ResolvedPathChanged') {
            return $e.Message
        }
        return 'Unavailable'
    }
}

Export-ModuleMember -Function Resolve-BarqCleanupRoot,New-BarqCleanupPlan,Get-BarqCleanupPreviewStats,Write-BarqCleanupRecord,Read-BarqCleanupPlan,Invoke-BarqCleanupCandidate,Assert-BarqCleanupPlanFresh,Get-BarqDownloadsPath,Resolve-BarqCleanupProtectedFolder

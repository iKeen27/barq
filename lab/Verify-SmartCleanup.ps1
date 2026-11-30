#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    if (($identity.Name -split '\\')[-1] -cne 'WDAGUtilityAccount') { throw 'Cleanup tests must run in Windows Sandbox.' }
} finally { $identity.Dispose() }

$results = 'C:\BarqCleanupResults'
$case = [guid]::NewGuid().ToString('N')
$caseHome = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Barq\CleanupLab\$case"
$root = [IO.Directory]::CreateDirectory((Join-Path $caseHome 'Temp')).FullName
$outside = [IO.Directory]::CreateDirectory((Join-Path $caseHome 'Outside')).FullName
$scriptPath = Join-Path $PSScriptRoot 'SmartCleanup.ps1'
$script:checks = [Collections.Generic.List[string]]::new()
$old = [datetime]::UtcNow.AddDays(-45)

function Assert-Check([bool]$Pass,[string]$Name) {
    if (!$Pass) { throw "FAIL $Name" }
    $script:checks.Add($Name)
}
function New-OldFile([string]$Path) {
    [IO.File]::WriteAllText($Path,'Temporary lab content')
    [IO.File]::SetCreationTimeUtc($Path,$old)
    [IO.File]::SetLastWriteTimeUtc($Path,$old)
    return $Path
}
function Read-Plan($Preview) {
    [IO.File]::ReadAllText($Preview.planPath) | ConvertFrom-Json
}
function Find-Candidate($Plan,[string]$Path) {
    $row = @($Plan.candidates | Where-Object path -EQ $Path)
    if ($row.Count -ne 1) { throw "Missing fixture candidate $([IO.Path]::GetFileName($Path))." }
    $row[0].number
}
function Save-FixturePlan($Plan,[string]$Path) {
    [IO.File]::WriteAllText($Path,($Plan | ConvertTo-Json -Depth 6))
}
function Assert-Rejected([string]$Message,[scriptblock]$Action) {
    $text = $null
    try { & $Action | Out-Null } catch { $text = $_.Exception.Message }
    Assert-Check ($text -like "*$Message*") $Message
}

try {
    $empty = & $scriptPath -LabCase $case -WhatIf
    Assert-Check ($empty.count -eq 0 -and $empty.logicalBytes -eq 0 -and !$empty.planPath) 'Empty preview succeeds without saving a plan under WhatIf'
    $remove = New-OldFile (Join-Path $root 'remove.tmp')
    $keep = New-OldFile (Join-Path $root 'unselected.tmp')
    $locked = New-OldFile (Join-Path $root 'locked.tmp')
    $changed = New-OldFile (Join-Path $root 'replaced.tmp')
    $escape = New-OldFile (Join-Path $root 'escape.tmp')
    $external = New-OldFile (Join-Path $outside 'redirected.tmp')
    $targetFolder = [IO.Directory]::CreateDirectory((Join-Path $root 'Switch')).FullName
    $redirected = New-OldFile (Join-Path $targetFolder 'redirected.tmp')
    $linked = New-OldFile (Join-Path $root 'with-hardlink.tmp')
    $linkPath = Join-Path $outside 'hardlink-copy.tmp'
    $null = New-Item -ItemType HardLink -Path $linkPath -Value $linked
    $shader = [IO.Directory]::CreateDirectory((Join-Path $root 'D3DSCache')).FullName
    $shaderFile = New-OldFile (Join-Path $shader 'cache.tmp')
    [IO.File]::WriteAllText((Join-Path $root 'recent.tmp'),'Recent')

    $preview = & $scriptPath -LabCase $case
    $plan = Read-Plan $preview
    Assert-Check ($preview.count -eq 6 -and [IO.File]::Exists($remove)) 'Preview lists only six old eligible files and performs no deletions'
    Assert-Check ($linked -notin $plan.candidates.path -and $shaderFile -notin $plan.candidates.path) 'Hard links and shader caches excluded'
    $removeId = Find-Candidate $plan $remove
    $lockedId = Find-Candidate $plan $locked
    $changeId = Find-Candidate $plan $changed
    $escapeId = Find-Candidate $plan $escape
    $redirectId = Find-Candidate $plan $redirected
    & $scriptPath -Apply -LabCase $case -PlanId $preview.planId -Select $removeId -WhatIf
    Assert-Check ([IO.File]::Exists($remove)) 'WhatIf preserves the selected file'

    $parked = Join-Path $root 'original-replaced.bin'
    [IO.File]::Move($changed,$parked)
    $null = New-OldFile $changed
    $parkedFolder = Join-Path $root 'Switch parked'
    $prefix = (Resolve-Path -LiteralPath $root).Path.TrimEnd('\') + '\'
    if (!(Resolve-Path -LiteralPath $targetFolder).Path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
        ![IO.Path]::GetFullPath($parkedFolder).StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw 'Test move left its fixture root.' }
    [IO.Directory]::Move($targetFolder,$parkedFolder)
    $null = New-Item -ItemType Junction -Path $targetFolder -Value $outside
    $pathRow = $plan.candidates | Where-Object number -EQ $escapeId
    $pathRow.path = $external
    Save-FixturePlan $plan $preview.planPath

    $handle = [IO.File]::Open($locked,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::ReadWrite)
    try {
        $apply = & $scriptPath -Apply -LabCase $case -PlanId $preview.planId -Select $removeId,$lockedId,$changeId,$escapeId,$redirectId -Confirm:$false
    } finally { $handle.Dispose() }
    $states = @{}
    foreach ($row in $apply.items) { $states[$row.number] = $row.status }
    Assert-Check ($states[$removeId] -eq 'Removed' -and ![IO.File]::Exists($remove)) 'Approved unchanged file removed'
    Assert-Check ($states[$lockedId] -eq 'Locked' -and [IO.File]::Exists($locked)) 'Locked file preserved'
    Assert-Check ($states[$changeId] -eq 'ChangedSincePreview' -and [IO.File]::Exists($changed)) 'Replacement with same size and timestamps preserved'
    Assert-Check ($states[$escapeId] -eq 'OutsideApprovedScope' -and [IO.File]::Exists($external)) 'Modified plan cannot escape the fixed Temp root'
    Assert-Check ($states[$redirectId] -eq 'ReparseAncestor' -and [IO.File]::Exists($external)) 'Junction substituted after preview preserves external file'
    Assert-Check ([IO.File]::Exists($keep)) 'Unselected candidate preserved'
    Assert-Check ($apply.removed -eq 1 -and $apply.removedLogicalBytes -gt 0 -and
        $null -ne $apply.observedFreeSpaceDeltaBytes) 'Logical bytes and measured volume change are distinct fields'
    $repeat = & $scriptPath -Apply -LabCase $case -PlanId $preview.planId -Select $removeId -Confirm:$false
    Assert-Check ($repeat.removed -eq 0 -and $repeat.removedLogicalBytes -eq 0 -and
        $repeat.items[0].status -eq 'Missing') 'A repeated selection reports missing without counting another deletion'

    $preview2 = & $scriptPath -LabCase $case
    $stale = Read-Plan $preview2
    $keepId = Find-Candidate $stale $keep
    $past = [datetime]::UtcNow.AddHours(-25)
    $stale.createdUtc = $past.ToString('o')
    $stale.cutoffTicks = $past.AddDays(-$stale.minimumAgeDays).Ticks
    Save-FixturePlan $stale $preview2.planPath
    Assert-Rejected 'Expired or invalid cleanup preview' { & $scriptPath -Apply -LabCase $case -PlanId $preview2.planId -Select $keepId -Confirm:$false }
    Assert-Check ([IO.File]::Exists($keep)) 'Stale preview performs no deletion'
    $evidence = @{status='Verified'; checks=$script:checks.ToArray(); deletedLogicalBytes=$apply.removedLogicalBytes
        observedFreeSpaceDeltaBytes=$apply.observedFreeSpaceDeltaBytes}
} catch {
    $evidence = @{status='Failed'; checks=$script:checks.ToArray(); error=$_.Exception.Message; location=$_.ScriptStackTrace}
}
$destination = Join-Path $results 'smart-cleanup.json'
$evidence | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $destination -Encoding UTF8
if ($evidence.status -ne 'Verified') { exit 1 }

#requires -Version 5.1
# Stage the real catalog and replace the OS boundary with synthetic responses.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $root ('.verification\essential-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$stage\lib"
foreach ($file in 'DesktopTweaks.ps1','DesktopPreferences.ps1','DesktopEssential.ps1') {
    if (!(Select-String -SimpleMatch $file -Path "$root\desktop\Build-Desktop.ps1")) { throw $file }
    Copy-Item "$root\desktop\$file" $stage
}
function Assert-Equal($Actual,$Expected) {
    if ($Actual -cne $Expected) { throw "Expected $Expected, got $Actual" }
}
. "$stage\DesktopPreferences.ps1"
Assert-Equal (Convert-PreferenceValue DWord 0 Download) HttpOnly
Assert-Equal (Convert-PreferenceValue DWord 42 Download) Unknown
Assert-Equal (Convert-PreferenceValue String '0' Download) Unknown
Assert-Equal (Convert-PreferenceValue DWord 1 LegacyLayout) Present
Add-Content "$stage\DesktopPreferences.ps1" -Encoding UTF8 -Value @'

function Read-PreferenceValue($Path,$Name,$Mode='Flag') {
    if ($Mode -eq 'Download') { return Convert-PreferenceValue DWord 0 $Mode }
    Convert-PreferenceValue DWord 1 $Mode
}
'@
function Get-CimInstance($Namespace,$ClassName,$Property,$Filter,$ErrorAction) {
    if ($denied) { throw 'Denied' }
    switch ($ClassName) {
        'SystemRestore' { [pscustomobject]@{SequenceNumber=8}; [pscustomobject]@{SequenceNumber=12} }
        'Win32_EncryptableVolume' { [pscustomobject]@{ProtectionStatus=0} }
        'Win32_Service' {
            [pscustomobject]@{Name='SysMain'; StartMode='Manual'; State='Running'}
            [pscustomobject]@{Name='WSearch'; StartMode='Auto'; State='Stopped'}
        }
        default { throw $ClassName }
    }
}
function Get-Acl($LiteralPath,$ErrorAction) {
    if ($denied) { throw 'Denied' }
    $acl = New-Object psobject
    $acl | Add-Member ScriptMethod GetAccessRules {
        [pscustomobject]@{AccessControlType='Deny'; FileSystemRights=2; PropagationFlags=0}
    }
    $acl
}
$engine = "$stage\DesktopTweaks.ps1"
$catalog = & $engine -Action Catalog | ConvertFrom-Json
$rows = @($catalog | Where-Object Page -eq EssentialReview)
Assert-Equal $rows.Count 10
Assert-Equal ($catalog | Where-Object Id -eq FolderDiscovery).Tier Direct
Assert-Equal @($catalog.Id | Sort-Object -Unique).Count $catalog.Count
$locales = foreach ($language in 'en','ar') {
    Get-Content "$root\ui\$language.json" -Raw -Encoding UTF8 | ConvertFrom-Json
}
$denied = $false
$hostSource = Get-Content "$root\desktop\host\AppsOperations.cs" -Raw
foreach ($row in $rows) {
    Assert-Equal $row.Tier Native
    Assert-Equal $row.Page EssentialReview
    $result = & $engine -Action Inspect -Id $row.Id | ConvertFrom-Json
    Assert-Equal $result.options.Count 0
    if (!$result.readings.Count) { throw $row.Id }
    switch ($row.Id) {
        'RestorePoint' { Assert-Equal $result.readings[0].value 'Value:12' }
        'BitLocker' { Assert-Equal $result.readings[0].value TweakReviewOff }
        'DeliveryOptimization' { Assert-Equal $result.readings[0].value TweakReviewHttpOnly }
        'StoreSearch' { Assert-Equal $result.readings[0].value TweakReviewPresent }
        'ServiceStartup' {
            Assert-Equal ($result.readings.value -join ',') 'TweakReviewManual,TweakReviewRunning,TweakReviewAuto,TweakReviewStopped,TweakReviewUnknown,TweakReviewUnknown'
        }
    }
    $keys = @($row.Label,$row.Warning,$row.Scope,"TweakHover$($row.Id)",'TweakCategoryEssential') + $result.readings.label
    if ($row.Destination) {
        if (!$hostSource.Contains('"' + $row.Destination + '"')) { throw $row.Destination }
        $keys += $row.Label + 'Open'
    }
    foreach ($key in $keys + $result.readings.value) {
        if ($key -match '^Value:\d+$') { continue }
        foreach ($locale in $locales) { if (!$locale.$key) { throw "Missing $key" } }
    }
    foreach ($action in 'Apply','Restore') {
        Assert-Equal (& $engine -Action $action -Id $row.Id | ConvertFrom-Json).status TweakUnavailable
    }
}
$denied = $true
foreach ($id in 'BitLocker','ServiceStartup','RestorePoint','StoreSearch') {
    $result = & $engine -Action Inspect -Id $id | ConvertFrom-Json
    foreach ($reading in $result.readings) { Assert-Equal $reading.value TweakReviewUnknown }
}
"PASS: $($catalog.Count) entries, 10 Essential reviews, EN/AR, fixed destinations, 20 rejected writes and synthetic access failures."

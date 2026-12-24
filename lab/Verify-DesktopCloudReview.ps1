#requires -Version 5.1
# Use staged test doubles only. Do not query packages, registry, files or running apps on the host.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $root ('.verification\cloud-' + [guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$stage\lib"
foreach ($file in 'DesktopTweaks.ps1','DesktopPreferences.ps1','DesktopCloudReview.ps1') {
    if (!(Select-String -SimpleMatch $file -Path "$root\desktop\Build-Desktop.ps1")) { throw $file }
    Copy-Item "$root\desktop\$file" $stage
}
function Check($actual,$expected) {
    if ($actual -cne $expected) { throw "Expected $expected but received $actual" }
}
$engine="$stage\DesktopTweaks.ps1"
. "$stage\DesktopPreferences.ps1"
Check (Convert-PreferenceValue String '2' StartupTask) Unknown
Check (Convert-PreferenceValue DWord 5 StartupTask) Unknown
$helper="$stage\DesktopCloudReview.ps1"
$source=Get-Content $helper -Raw
$source=$source.Replace('Get-CimInstance','Get-FixtureCim').Replace('Get-AppxPackage','Get-FixturePackage').Replace('Read-PreferenceValue','Read-FixturePreference')
Set-Content $helper $source -Encoding UTF8
function Get-FixtureCim($ClassName,$Filter,$Property,$ErrorAction) {
    if ($deny) { throw 'Denied' }
    if ($ClassName -eq 'Win32_Process' -and $Property -eq 'Name' -and $Filter -match "^Name='OneDrive\.exe' AND SessionId=\d+$") {
        if ($running) { [pscustomobject]@{Name='OneDrive.exe'} }
    } elseif ($ClassName -eq 'Win32_OptionalFeature' -and $Property -eq 'InstallState' -and $Filter -eq "Name='Recall'") {
        [pscustomobject]@{InstallState=$feature}
    } else { throw 'Wrong CIM query' }
}
function Get-FixturePackage($Name,$ErrorAction) {
    if ($deny -or $Name -ne 'Microsoft.Copilot') { throw 'Denied' }
    [pscustomobject]@{PackageFamilyName=$fixtureFamily;PackageFullName='fixture'}
}
function Get-FixturePackageManifest($Package,$ErrorAction) {
    if ($Package -ne 'fixture') { throw 'Wrong package' }
    [xml]"<Package xmlns:t='urn:fixture'><t:Extension Category='windows.startupTask'>$tasks</t:Extension></Package>"
}
function Read-FixturePreference($Path,$Name,$Mode='Flag') {
    if ($deny) { return 'Unknown' }
    switch ("$Path\$Name") {
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive\DisableFileSyncNGSC' { return 'On' }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\AllowRecallEnablement' { return 'On' }
        'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\DisableAIDataAnalysis' { return 'Unset' }
        'HKCU\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\DisableAIDataAnalysis' { return 'Off' }
        'HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\Microsoft.Copilot_8wekyb3d8bbwe\Example.App\State' {
            return Convert-PreferenceValue DWord $taskState $Mode
        }
        default { throw 'Unexpected preference' }
    }
}
function Inspect-CloudRow($key) {
    $json=& $engine -Action Inspect -Id $key
    if ($json -match 'Example\.App|8wekyb3d8bbwe|HKCU|HKLM|fixture') { throw 'Raw identifier exposed' }
    $result=$json | ConvertFrom-Json
    Check $result.options.Count 0
    $result.readings
}
$running=$true
$feature=1
$taskState=2
$fixtureFamily='Microsoft.Copilot_8wekyb3d8bbwe'
$tasks='<t:StartupTask TaskId="Example.App"/>'
$deny=$false
$catalog=& $engine -Action Catalog | ConvertFrom-Json
$entries=@($catalog | Where-Object Page -eq CloudReview)
Check $entries.Count 3
$expected=@{
    OneDriveSync='TweakReviewRunning,TweakReviewOn'
    CopilotStartup='TweakReviewInstalled,TweakReviewOn'
    RecallSnapshots='TweakReviewOn,TweakReviewOn,TweakReviewUnset,TweakReviewOff'
}
$hostSource=Get-Content "$root\desktop\host\AppsOperations.cs" -Raw
foreach ($row in $entries) {
    Check $row.Tier Native
    Check $hostSource.Contains('"'+$row.Destination+'"') $true
    $readings=@(Inspect-CloudRow $row.Id)
    Check ($readings.value -join ',') $expected[$row.Id]
    foreach ($lang in 'ar','en') {
        $locale=Get-Content "$root\ui\$lang.json" -Raw -Encoding UTF8 | ConvertFrom-Json
        $keys=@($row.Label,$row.Warning,$row.Label+'Open',"TweakHover$($row.Id)",$row.Scope,'TweakReviewOffByUser','TweakReviewOffByPolicy','TweakReviewOnByPolicy','TweakReviewNotDetected') + $readings.label + $readings.value
        foreach ($key in $keys) { if (!$locale.$key) { throw "Missing $key" } }
    }
    foreach ($action in 'Apply','Restore') {
        Check (& $engine -Id $row.Id -Action $action | ConvertFrom-Json).status TweakUnavailable
    }
    $deny=$true
    foreach ($reading in (Inspect-CloudRow $row.Id)) { Check $reading.value TweakReviewUnknown }
    $deny=$false
}
$running=$false
Check (Inspect-CloudRow OneDriveSync)[0].value TweakReviewNotDetected
foreach ($feature in 2,3,4) {
    Check (Inspect-CloudRow RecallSnapshots)[0].value @('TweakReviewOff','TweakReviewNotDetected','TweakReviewUnknown')[$feature-2]
}
foreach ($taskState in 0..4) {
    Check (Inspect-CloudRow CopilotStartup)[1].value @('TweakReviewOff','TweakReviewOffByUser','TweakReviewOn','TweakReviewOffByPolicy','TweakReviewOnByPolicy')[$taskState]
}
$tasks+=$tasks
Check (Inspect-CloudRow CopilotStartup)[1].value TweakReviewUnknown
$tasks=''
Check (Inspect-CloudRow CopilotStartup)[1].value TweakReviewNotDetected
$fixtureFamily='Microsoft.MicrosoftOfficeHub_8wekyb3d8bbwe'
Check (Inspect-CloudRow CopilotStartup)[0].value TweakReviewAbsent
'PASS: eight cloud and startup readings, policy scope, consumer package isolation, EN/AR, denied access and six refused writes.'

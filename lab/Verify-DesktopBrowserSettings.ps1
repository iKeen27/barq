#requires -Version 5.1
# Isolated catalog, simulated browser discovery and policy values, no real launches.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $root ('.verification\browser-settings-' + [guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$stage\lib"
Copy-Item "$root\desktop\DesktopTweaks.ps1" $stage
$engine="$stage\DesktopTweaks.ps1"
$handler="$stage\DesktopAppReview.ps1"
$source=Get-Content "$root\desktop\DesktopAppReview.ps1" -Raw
$source=$source.Replace('[IO.File]::Exists($path)','$installed').Replace('Start-Process','Invoke-FakeLaunch').Replace('Get-FileHash','Get-FixtureHash')
if ($source.Contains('Start-Process') -or $source.Contains('[IO.File]::Exists')) { throw 'Fixture isolation failed' }
Set-Content $handler $source -Encoding UTF8
Set-Content "$stage\DesktopPreferences.ps1" -Encoding UTF8 -Value @'
function Read-PreferenceValue($Path,$Name) {
    if ($Name -ne $expectedPolicy) { throw "Unexpected policy $Name" }
    if (!$policyValues.ContainsKey($Path)) { throw "Unexpected path $Path" }
    $policyValues[$Path]
}
'@
function Get-FixtureHash($LiteralPath,$Algorithm,$ErrorAction) {
    if (!$LiteralPath.EndsWith($expectedExe) -or $Algorithm -ne 'SHA256') { throw 'Wrong hash target' }
    @{Hash=$fixtureDigest}
}
function Get-AuthenticodeSignature($LiteralPath) {
    if (!$LiteralPath.EndsWith($expectedExe)) { throw 'Wrong browser' }
    @{Status=$trust;SignerCertificate=@{Subject=$fixturePublisher}}
}
$launches=[Collections.ArrayList]::new()
function Invoke-FakeLaunch($FilePath,$ArgumentList) {
    if (!$FilePath.EndsWith($expectedExe)) { throw 'Wrong launch target' }
    $null=$launches.Add($ArgumentList)
}
function Check($actual,$expected) {
    if ($actual -cne $expected) { throw "Expected $expected, got $actual" }
}
$catalog=& $engine -Action Catalog | ConvertFrom-Json
$routes=@{
    EdgeStartupBoost='edge://settings/system'
    EdgeBackgroundApps='edge://settings/system'
    BraveBackgroundApps='brave://settings/system'
    EdgeFeed='edge://newtab/'
    BraveBackground='brave://newtab/'
}
foreach ($id in $routes.Keys) {
    $entry=$catalog | Where-Object Id -eq $id
    Check $entry.Page AppReview
    Check $entry.Tier Native
    Check $entry.Category Advanced
    $edge=$id.StartsWith('Edge')
    $expectedExe=if ($edge) {'\Microsoft\Edge\Application\msedge.exe'} else {'\BraveSoftware\Brave-Browser\Application\brave.exe'}
    $fixturePublisher=if ($edge) {'CN=Microsoft Corporation, C=US'} else {'CN=Brave Software, Inc., C=US'}
    $vendor=if ($edge) {'Microsoft\Edge'} else {'BraveSoftware\Brave'}
    $expectedPolicy=if ($id -eq 'EdgeStartupBoost') {'StartupBoostEnabled'} else {'BackgroundModeEnabled'}
    $policyValues=@{
        "HKLM\SOFTWARE\Policies\$vendor"='Off'
        "HKCU\SOFTWARE\Policies\$vendor"='On'
        "HKLM\SOFTWARE\Policies\$vendor\Recommended"='Unset'
        "HKCU\SOFTWARE\Policies\$vendor\Recommended"='Unknown'
    }
    $trust='Valid'
    $installed=$true
    $fixtureDigest='A'*64
    $launches.Clear()
    $preview=& $engine -Id $id -Action Inspect | ConvertFrom-Json
    Check $preview.current TweakAppReady
    Check $launches.Count 0
    $keys=@($entry.Label,$entry.Warning,$entry.Label+'Open',"TweakHover$id",'TweakBrowserPolicyNote')
    if ($routes[$id].EndsWith('/system')) {
        $expected=if ($edge) {'TweakReviewOff,TweakReviewUnset,TweakReviewOn,TweakReviewUnknown'} else {'TweakReviewOff,TweakReviewOn'}
        Check ($preview.readings.value -join ',') $expected
        $keys+=$preview.readings.label + $preview.readings.value
    } else { Check ($null -eq $preview.readings) $true }
    foreach ($language in 'ar','en') {
        $locale=Get-Content "$root\ui\$language.json" -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in $keys) { if (!$locale.$key) { throw "Missing $key" } }
    }
    foreach ($action in 'Apply','Restore') {
        Check (& $engine -Id $id -Action $action | ConvertFrom-Json).status TweakUnavailable
    }
    $installed=$false
    Check (& $handler -Id $id | ConvertFrom-Json).current TweakAppMissing
    $installed=$true
    $trust='NotSigned'
    Check (& $handler -Id $id | ConvertFrom-Json).current TweakAppUnknown
    $trust='Valid'
    $validPublisher=$fixturePublisher
    $fixturePublisher='CN=Other, C=US'
    Check (& $handler -Id $id | ConvertFrom-Json).current TweakAppUnknown
    $fixturePublisher=$validPublisher
    $fixtureDigest='B'*64
    try { & $handler -Id $id -Action Confirm -Expected $preview.token; throw 'Changed executable accepted' }
    catch { if ($_.Exception.Message -ne 'Refresh the application status.') { throw } }
    $fixtureDigest='A'*64
    try { & $handler -Id $id -Action Confirm -Expected ('0'*64); throw 'Stale token accepted' }
    catch { if ($_.Exception.Message -ne 'Refresh the application status.') { throw } }
    Check $launches.Count 0
    Check (& $handler -Id $id -Action Confirm -Expected $preview.token | ConvertFrom-Json).status TweakAppOpened
    Check $launches.Count 1
    Check $launches[0] $routes[$id]
}
'PASS: five browser routes, policy scopes, EN/AR, absent and untrusted browsers, stale tokens, no real launches.'

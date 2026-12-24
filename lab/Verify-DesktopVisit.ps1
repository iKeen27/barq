#requires -Version 5.1
# Only use staged files, synthetic reports, mocked collectors and synthetic OBS exports.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $root ('.verification\visits-'+[guid]::NewGuid().ToString('N'))
$pkg="$stage\package"
$null=New-Item -ItemType Directory -Path "$pkg\lib"
foreach ($name in 'Measure.ps1','Inspect.ps1','ObsRecordingProfile.ps1','ObsSceneCollection.ps1','lib\Barq.Report.psm1') {
    Copy-Item "$root\$name" "$pkg\$name"
}
$common=Get-Content "$root\lib\Barq.Common.psm1" -Raw -Encoding UTF8
$common=$common.Replace("Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq'",'Join-Path $PSScriptRoot ''..\..\output''')
if (!$common.Contains('..\..\output')) { throw 'Data root isolation failed' }
Set-Content "$pkg\lib\Barq.Common.psm1" $common -Encoding UTF8
Copy-Item "$root\desktop\DesktopVisit.ps1" $pkg
$worker="$pkg\DesktopVisit.ps1"
Set-Content "$pkg\lib\Barq.Inspect.psm1" @'
function Get-BarqInspect { @{windowsBuild=26100;windowsRevision=1;architecture='x64';powerSource='AC';powerPlan=$null;powerPlanStatus='Unknown'} }
'@
Set-Content "$pkg\lib\Barq.Collect.psm1" @'
function Invoke-BarqCollect($conditions,$inspection,$dataRoot) {
    if ($dataRoot -notmatch 'visits-[a-f0-9]{32}') { throw 'Fixture only' }
    if (Test-Path "$dataRoot\simulate-race") {
        $target=Get-ChildItem "$dataRoot\Visits\*\Barq-Measure.json" | Select-Object -First 1
        [IO.File]::AppendAllText($target.FullName,' ')
    }
    @{frames=@{status='Observed';p50Ms=5;p95Ms=8;p99Ms=10;maxMs=20;spikeCount=0;sampleCount=100;spikeThresholdMs=25}
      boot=@{status='Unavailable'};gateway=@{status='NotRequested'};epic=@{status='NotRequested'};processes=@()}
}
'@
function Check($actual,$expected) { if ($actual -cne $expected) { throw "Expected $expected, received $actual" } }
function Reject($fn,$pattern) {
    try { & $fn } catch { if ($_.Exception.Message -like $pattern) { return }; throw }
    throw "Expected rejection: $pattern"
}
function Settings($values) { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($values|ConvertTo-Json -Compress))) }
Check (& $worker -Action Inspect | ConvertFrom-Json).windowsBuild 26100
$conditions=@{scenario='PrivateCreative';rendering='Performance';warmedUp=$true;durationSeconds='30';fpsCap='0';width='1920';height='1080';refreshHz='144';displayMode='Fullscreen';vSync='Off';inputDevice='MouseKeyboard';workload='GameOnly';networkLink='Ethernet'}
Reject { & $worker -Action Before -Settings (Settings @{durationSeconds=121}) } '*numeric*'
$before=& $worker -Action Before -Settings (Settings $conditions) | ConvertFrom-Json
Check $before.visit.comparison.status BeforeOnly
$path=$before.path
if (![IO.Path]::GetFullPath($path).StartsWith("$stage\output\")) { throw 'Unexpected visit destination' }
$hash=(Get-FileHash -LiteralPath $path).Hash
Check (& $worker -Action Compare -Source $path -Expected $hash | ConvertFrom-Json).visit.visitId $before.visit.visitId
$conditions.matchedSetup=$true
Reject { & $worker -Action After -Source $path -Expected ('A'*64) -Settings (Settings $conditions) } '*changed*'
$null=New-Item -ItemType File -Path "$stage\output\simulate-race"
Reject { & $worker -Action After -Source $path -Expected $hash -Settings (Settings $conditions) } '*changed*'
Rename-Item -LiteralPath "$stage\output\simulate-race" -NewName 'completed-race'
$hash=(Get-FileHash -LiteralPath $path).Hash
Check (& $worker -Action Compare -Source $path -Expected $hash | ConvertFrom-Json).visit.comparison.status BeforeOnly
$after=& $worker -Action After -Source $path -Expected $hash -Settings (Settings $conditions) | ConvertFrom-Json
Check $after.visit.comparison.status ObservedDifference
Check $after.visit.comparison.frameDeltas.p99Ms 0
$hash=(Get-FileHash -LiteralPath $path).Hash
Reject { & $worker -Action After -Source $path -Expected $hash -Settings (Settings $conditions) } '*already has*'
$profile="$stage\basic.ini"
Set-Content $profile @('[Output]','Mode=Simple','[SimpleOutput]','RecFormat=mkv','RecQuality=Small','RecEncoder=x264') -Encoding ASCII
$preview=& $worker -Action Profile -Source $profile | ConvertFrom-Json
Check $preview.status ObsPreviewed
Reject { & $worker -Action Profile -Source $profile -Expected 'stale' } '*changed*'
$copy=& $worker -Action Profile -Source $profile -Expected $preview.selection | ConvertFrom-Json
Check $copy.status ObsPrepared
$scene="$stage\scene.json"
Set-Content $scene '{"name":"Sample","sources":[{"id":"scene","name":"Intro","settings":{"items":[{"name":"Image","visible":true}]}},{"id":"image_source","name":"Image","settings":{"file":"image.png"}}]}' -Encoding ASCII
Check (& $worker -Action Scenes -Source $scene | ConvertFrom-Json).status ObsSceneBlocked
Set-Content "$stage\image.png" 'fixture bytes' -Encoding ASCII
$preview=& $worker -Action Scenes -Source $scene | ConvertFrom-Json
Check $preview.status ObsScenePreviewed
$collection=& $worker -Action Scenes -Source $scene -Expected $preview.selection | ConvertFrom-Json
Check $collection.status ObsScenePrepared
Rename-Item -LiteralPath $pkg -NewName 'moved'
Check (Test-Path -LiteralPath ([IO.Path]::GetFullPath("$($copy.path)\basic.ini"))) $true
Check (Test-Path -LiteralPath ([IO.Path]::GetFullPath($collection.path))) $true
'PASS: isolated visit, comparison, stale/duplicate After, profile and scene previews, missing media, durable synthetic imports.'

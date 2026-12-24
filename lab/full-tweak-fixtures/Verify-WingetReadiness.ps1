$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$directory = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('winget-readiness-' + [guid]::NewGuid().ToString('N')))).FullName
$entry = Join-Path $directory 'WingetCatalog.ps1'
$body = [IO.File]::ReadAllText((Join-Path $package 'WingetCatalog.ps1'))
$start = $body.IndexOf('function Get-BarqInstallerRegistration {')
$end = if ($start -ge 0) { $body.IndexOf('if ($Action -eq ''Readiness'') {',$start) } else {-1}
if ($end -le $start -or $start -lt 0) { throw 'Cannot isolate the WinGet and network probes.' }
$probes = @'
function Get-BarqInstallerRegistration {
    if ($scenario -eq 'Denied') { throw 'Fixture registration access denied.' }
    if ($scenario -ne 'Unregistered') { @{PackageFamilyName='Microsoft.DesktopAppInstaller_8wekyb3d8bbwe'} }
}
function Test-BarqWinGetAlias { $scenario -ne 'AliasMissing' }
function Test-BarqNetworkAvailable { $scenario -ne 'NoNetwork' }
function Invoke-BarqWinGetProbe([string]$Arguments,[int]$TimeoutSeconds) {
    switch -Exact ($Arguments) {
        '--version' {
            if ($scenario -eq 'ClientUnavailable') { return @{exitCode=$null; output=''} }
            return @{exitCode=0; output='v1.10.50'}
        }
        'source export --name winget --disable-interactivity' {
            if ($scenario -eq 'ExportUnavailable') { return @{exitCode=1; output=''} }
            $endpoint = if ($scenario -eq 'UnexpectedSource') { 'https://example.invalid/cache' } else { 'https://cdn.winget.microsoft.com/cache' }
            $json = @{Name='winget'; Type='Microsoft.PreIndexed.Package'; Arg=$endpoint
                Identifier='Microsoft.Winget.Source_8wekyb3d8bbwe'; TrustLevel=@('Trusted','StoreOrigin')} | ConvertTo-Json -Compress
            return @{exitCode=0; output=$json}
        }
        'search --id 7zip.7zip --exact --source winget --disable-interactivity' {
            $code = switch ($scenario) {
                'Agreement' {-1978335162}
                'SearchUnavailable' {1}
                'SearchTimedOut' {$null}
                default {0}
            }
            return @{exitCode=$code; output='Fixture'}
        }
        default { throw "Unexpected probe: $Arguments." }
    }
}
'@
[IO.File]::WriteAllText($entry,($body.Substring(0,$start) + $probes + [Environment]::NewLine + $body.Substring($end)))

$scenarios = [ordered]@{
    Denied=@('WingetClientUnknown','WingetSourceNotChecked')
    Unregistered=@('WingetInstallerUnregistered','WingetSourceNotChecked')
    AliasMissing=@('WingetAliasUnavailable','WingetSourceNotChecked')
    ClientUnavailable=@('WingetClientUnavailable','WingetSourceNotChecked')
    ExportUnavailable=@('WingetClientResponded','WingetSourceUnavailable')
    UnexpectedSource=@('WingetClientResponded','WingetSourceUnexpected')
    NoNetwork=@('WingetClientResponded','WingetSourceNoNetwork')
    Agreement=@('WingetClientResponded','WingetSourceAgreementRequired')
    SearchUnavailable=@('WingetClientResponded','WingetSourceUnavailable')
    SearchTimedOut=@('WingetClientResponded','WingetSourceUnavailable')
    Ready=@('WingetClientResponded','WingetSourceResponded')
}
foreach ($scenario in $scenarios.Keys) {
    $status = & $entry -Action Readiness
    if ($status.client -cne $scenarios[$scenario][0] -or $status.source -cne $scenarios[$scenario][1]) {
        throw "Readiness scenario $scenario returned $($status.client) / $($status.source)."
    }
}

$scenario = 'NoNetwork'
$list = Join-Path $directory 'Offline.barq-apps.json'
& $entry -Action SaveList -BatchIds 'Mozilla.Firefox' -ListPath $list
if ((& $entry -Action ReadList -ListPath $list).id -cne 'Mozilla.Firefox' -or
    'Mozilla.Firefox' -cnotin @(& $entry -Action Catalog).id) { throw 'The offline catalog or saved-list path failed.' }
[pscustomobject]@{fixture='Verified'; scenarios=$scenarios.Count; offlineList=$true; nativeProbe=$false}

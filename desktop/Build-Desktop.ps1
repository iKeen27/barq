#requires -Version 5.1
[CmdletBinding()]
param(
    # Optional. Bundles WebView2 for PCs without it, at roughly 400 MB in the ZIP.
    [string]$RuntimeCab,
    [string]$OutputDirectory,
    [switch]$NoRestore
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$runtimeVersion = '158.0.4370.45'
$runtimeHash = 'A7D41BC8B51F5594130113C8E218742A2762FBC74C4EE4C2A4E59B9EC172AFF5'
if ($RuntimeCab) {
    $cab = (Resolve-Path -LiteralPath $RuntimeCab).ProviderPath
    if ((Get-FileHash -LiteralPath $cab -Algorithm SHA256).Hash -cne $runtimeHash) {
        throw "Provide the reviewed WebView2 Fixed Version $runtimeVersion x64 CAB."
    }
}
if (!$OutputDirectory) {
    $OutputDirectory = Join-Path $root ('.verification\desktop-' + [guid]::NewGuid().ToString('N').Substring(0,8))
}
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw 'Choose a new output directory.' }
$null = New-Item -Path $output -ItemType Directory
$package = Join-Path $output 'Barq-Desktop'

$frontend = Join-Path $PSScriptRoot 'frontend'
Push-Location -LiteralPath $frontend
try {
    if (!$NoRestore) {
        & npm.cmd ci --ignore-scripts --no-audit --no-fund | Out-Host
        if ($LASTEXITCODE) { throw 'Frontend dependency restore failed.' }
    }
    & npm.cmd run build | Out-Host
    if ($LASTEXITCODE) { throw 'Frontend build failed.' }
} finally { Pop-Location }

# Only the display data is embedded. Package operations still validate IDs in PowerShell.
$apps = @(& (Join-Path $root 'WingetCatalog.ps1') -Action Catalog)
$tools = @(& (Join-Path $root 'PortableTools.ps1') -Action Catalog)
foreach ($items in @($apps,$tools)) {
    if (!$items.Count -or @($items | Group-Object id | Where-Object Count -gt 1).Count) {
        throw 'Empty catalog or duplicate identifiers.'
    }
}
foreach ($app in $apps) {
    if (![IO.File]::Exists((Join-Path $root "ui\app-icons\$($app.id).png"))) { throw "Missing icon for $($app.id)" }
    $app | Add-Member -NotePropertyName hasIcon -NotePropertyValue $true
}
$manifest = Join-Path $output 'Barq.Catalog.json'
$json = ConvertTo-Json -InputObject @{apps=$apps; tools=$tools} -Depth 8 -Compress
[IO.File]::WriteAllText($manifest,$json,[Text.UTF8Encoding]::new($false))
$publish = @('publish',(Join-Path $PSScriptRoot 'host\Barq.csproj'),'-c','Release','-o',$package,'--nologo',"-p:BarqCatalog=$manifest")
if ($NoRestore) { $publish += '--no-restore' }
& dotnet @publish | Out-Host
if ($LASTEXITCODE) { throw 'Host publish failed.' }

# Reuse the existing standard allowlist, including the verified PresentMon and no lab payload.
$legacy = & (Join-Path $root 'Build-Barq.ps1') -OutputDirectory (Join-Path $output 'baseline')
$windows = Join-Path $package 'windows'
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($legacy.FullName, $windows)
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopApps.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopHistory.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopVisit.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopHandoff.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'frontend\src\paper.css') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopUpdateProfile.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopRecoveryGuide.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopOverview.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopTweaks.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopShellPreference.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopAdvanced.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopEssential.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopPreferences.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopCloudReview.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopAppReview.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopDns.ps1') -Destination $windows
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'DesktopMaintenance.ps1') -Destination $windows

$webroot = Join-Path $package 'frontend'
Copy-Item -LiteralPath (Join-Path $frontend 'dist') -Destination $webroot -Recurse
$null = New-Item -Path (Join-Path $webroot 'locale') -ItemType Directory
foreach ($language in 'en','ar') {
    Copy-Item -LiteralPath (Join-Path $windows "ui\$language.json") -Destination (Join-Path $webroot 'locale')
}
Copy-Item -LiteralPath (Join-Path $windows 'ui\app-icons') -Destination $webroot -Recurse

if ($RuntimeCab) {
    & expand.exe $cab '-F:*' $package | Out-Null
    if ($LASTEXITCODE) { throw 'WebView2 runtime extraction failed.' }
    $expanded = Join-Path $package "Microsoft.WebView2.FixedVersionRuntime.$runtimeVersion.x64"
    $runtime = Join-Path $package 'WebView2Runtime'
    Move-Item -LiteralPath $expanded -Destination $runtime
    $browser = Join-Path $runtime 'msedgewebview2.exe'
    if (![IO.File]::Exists($browser) -or [Diagnostics.FileVersionInfo]::GetVersionInfo($browser).ProductVersion -ne $runtimeVersion) {
        throw 'Unexpected WebView2 runtime version.'
    }
}

$zip = Join-Path $output 'Barq-Desktop-candidate.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($package, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
Get-Item -LiteralPath $zip

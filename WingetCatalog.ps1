#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Catalog','Check','Install','Uninstall','InstallBatch','ReadList','SaveList')][string]$Action = 'Catalog',
    [string]$Id,
    [string]$BatchIds,
    [string]$ListPath
)

$ErrorActionPreference = 'Stop'
$catalog = @(
    [pscustomobject]@{name='7-Zip'; id='7zip.7zip'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Notepad++'; id='Notepad++.Notepad++'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='VLC'; id='VideoLAN.VLC'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Google Chrome'; id='Google.Chrome'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Mozilla Firefox'; id='Mozilla.Firefox'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Brave'; id='Brave.Brave'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Steam'; id='Valve.Steam'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Epic Games Launcher'; id='EpicGames.EpicGamesLauncher'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Discord'; id='Discord.Discord'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Microsoft PowerToys'; id='Microsoft.PowerToys'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Visual Studio Code'; id='Microsoft.VisualStudioCode'; source='winget'; category='AppUtilities'}
)
if ($Action -eq 'Catalog') { return $catalog }

if (($Action -in 'ReadList','SaveList') -ne [bool]$ListPath) { throw 'Provide a path only when reading or saving an install list.' }
$requested = if ($Action -eq 'ReadList') {
    if ($Id -or $BatchIds) { throw 'Provide the install list path only.' }
    if ([IO.FileInfo]::new($ListPath).Length -gt 8192) { throw 'Install list exceeds 8 KiB.' }
    $json = [IO.File]::ReadAllText($ListPath).TrimStart()
    if (!$json.StartsWith('{',[StringComparison]::Ordinal)) { throw 'Unsupported Barq install list.' }
    $list = ConvertFrom-Json -InputObject $json
    if (!$list -or $list.kind -cne 'BarqInstallList' -or
        ($list.schemaVersion -isnot [int] -and $list.schemaVersion -isnot [long]) -or $list.schemaVersion -ne 1 -or
        @($list.PSObject.Properties).Count -ne 3 -or $list.packageIds -isnot [Array] -or
        @($list.packageIds | Where-Object { $_ -isnot [string] }).Count) { throw 'Unsupported Barq install list.' }
    $list.packageIds
} elseif ($Action -in 'InstallBatch','SaveList') {
    if ($Id -or !$BatchIds) { throw 'Provide an install list using BatchIds.' }
    $BatchIds.Split(',')
} else {
    if ($BatchIds) { throw 'BatchIds is only supported for install lists.' }
    $Id
}
$packages = @($catalog | Where-Object { $_.id -cin $requested })
if (!$packages.Count -or $packages.Count -ne @($requested).Count) {
    throw 'Select unique exact package IDs from the Barq catalog.'
}
if ($Action -eq 'ReadList') { return $packages }
if ($Action -eq 'SaveList') {
    $path = [IO.Path]::GetFullPath($ListPath)
    if ([IO.File]::Exists($path)) { throw 'Choose a new install list filename.' }
    $json = [ordered]@{kind='BarqInstallList'; schemaVersion=1; packageIds=@($packages.id)} | ConvertTo-Json
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temp, $json + [Environment]::NewLine)
        [IO.File]::Move($temp,$path)
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    return
}
$sourceName = $packages[0].source

$local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
$winget = Join-Path $local 'Microsoft\WindowsApps\winget.exe'
if (!(Test-Path -LiteralPath $winget -PathType Leaf)) {
    throw 'WinGet is unavailable for this account. Install or enable Microsoft App Installer in Windows.'
}
$sourceJson = & $winget source export --name $sourceName --disable-interactivity
if ($LASTEXITCODE -ne 0) { throw 'WinGet could not export the catalog source.' }
$source = ($sourceJson -join "`n") | ConvertFrom-Json
if ($source.Name -cne $sourceName -or $source.Type -cne 'Microsoft.PreIndexed.Package' -or
    $source.Arg -cne 'https://cdn.winget.microsoft.com/cache' -or
    $source.Identifier -cne 'Microsoft.Winget.Source_8wekyb3d8bbwe' -or
    'StoreOrigin' -cnotin $source.TrustLevel) {
    throw 'The configured WinGet source does not match the Microsoft community source. Review winget source list.'
}

function Invoke-CatalogPackage($Package) {
    $selection = @('--id', $Package.id, '--exact', '--source', $Package.source)
    $installCode = 0
    $uninstallCode = $null
    if ($Action -in 'Install','InstallBatch') {
        & $winget install @selection --interactive --no-upgrade
        $installCode = $LASTEXITCODE
        Write-Host "`nWinGet install exit code: $installCode"
    }
    if ($Action -eq 'Uninstall') {
        & $winget uninstall @selection --interactive
        $uninstallCode = $LASTEXITCODE
        Write-Host "`nWinGet uninstall exit code: $uninstallCode"
    }

    Write-Host "`nInstalled package check for $($Package.id)"
    & $winget list @selection
    $listCode = $LASTEXITCODE
    Write-Host "WinGet list exit code: $listCode"
    [pscustomobject]@{id=$Package.id; action=$Action; installExitCode=$installCode; uninstallExitCode=$uninstallCode; listExitCode=$listCode}
}

foreach ($package in $packages) {
    if ($Action -eq 'InstallBatch') { Write-Host "`n--- $($package.name) ---" }
    Invoke-CatalogPackage $package
}

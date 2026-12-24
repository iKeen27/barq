#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Catalog','Readiness','Check','Install','Uninstall','InstallBatch','ReadList','SaveList')][string]$Action = 'Catalog',
    [string]$Id,
    [string]$BatchIds,
    [string]$ListPath,
    [string]$ReceiptPath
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
    [pscustomobject]@{name='Vivaldi'; id='Vivaldi.Vivaldi'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='LibreWolf'; id='LibreWolf.LibreWolf'; source='winget'; category='AppBrowsers'}
    [pscustomobject]@{name='Battle.net'; id='Blizzard.BattleNet'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='EA App'; id='ElectronicArts.EADesktop'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='GOG Galaxy'; id='GOG.Galaxy'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Ubisoft Connect'; id='Ubisoft.Connect'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='GeForce NOW'; id='Nvidia.GeForceNow'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='Playnite'; id='Playnite.Playnite'; source='winget'; category='AppGaming'}
    [pscustomobject]@{name='CPU-Z'; id='CPUID.CPU-Z'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='GPU-Z'; id='TechPowerUp.GPU-Z'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='HWiNFO'; id='REALiX.HWiNFO'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='HWMonitor'; id='CPUID.HWMonitor'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='MSI Afterburner'; id='Guru3D.Afterburner'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='CrystalDiskInfo'; id='CrystalDewWorld.CrystalDiskInfo'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='CrystalDiskMark'; id='CrystalDewWorld.CrystalDiskMark'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='Cinebench R23'; id='Maxon.CinebenchR23'; source='winget'; category='AppHardware'}
    [pscustomobject]@{name='OBS Studio'; id='OBSProject.OBSStudio'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Audacity'; id='Audacity.Audacity'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Blender'; id='BlenderFoundation.Blender'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='HandBrake'; id='HandBrake.HandBrake'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='GIMP'; id='GIMP.GIMP.3'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Paint.NET'; id='dotPDN.PaintDotNet'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='ShareX'; id='ShareX.ShareX'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='AIMP'; id='AIMP.AIMP'; source='winget'; category='AppMedia'}
    [pscustomobject]@{name='Telegram Desktop'; id='Telegram.TelegramDesktop'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Signal'; id='OpenWhisperSystems.Signal'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Microsoft Teams'; id='Microsoft.Teams'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Zoom'; id='Zoom.Zoom'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Slack'; id='SlackTechnologies.Slack'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='TeamSpeak 3'; id='TeamSpeakSystems.TeamSpeakClient'; source='winget'; category='AppChat'}
    [pscustomobject]@{name='Adobe Acrobat Reader'; id='Adobe.Acrobat.Reader.64-bit'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='SumatraPDF'; id='SumatraPDF.SumatraPDF'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='LibreOffice'; id='TheDocumentFoundation.LibreOffice'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Obsidian'; id='Obsidian.Obsidian'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Thunderbird'; id='Mozilla.Thunderbird'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Google Drive'; id='Google.GoogleDrive'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Dropbox'; id='Dropbox.Dropbox'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='Microsoft OneDrive'; id='Microsoft.OneDrive'; source='winget'; category='AppOffice'}
    [pscustomobject]@{name='WinRAR'; id='RARLab.WinRAR'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Everything'; id='voidtools.Everything'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Revo Uninstaller'; id='RevoUninstaller.RevoUninstaller'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='WizTree'; id='AntibodySoftware.WizTree'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Rufus'; id='Rufus.Rufus'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Bitwarden'; id='Bitwarden.Bitwarden'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='LocalSend'; id='LocalSend.LocalSend'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Internet Download Manager'; id='Tonec.InternetDownloadManager'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='AnyDesk'; id='AnyDesk.AnyDesk'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='TeamViewer'; id='TeamViewer.TeamViewer'; source='winget'; category='AppUtilities'}
    [pscustomobject]@{name='Git'; id='Git.Git'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='GitHub Desktop'; id='GitHub.GitHubDesktop'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Node.js LTS'; id='OpenJS.NodeJS.LTS'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Python 3.14'; id='Python.Python.3.14'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='PowerShell 7'; id='Microsoft.PowerShell'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Windows Terminal'; id='Microsoft.WindowsTerminal'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='.NET Desktop Runtime 8'; id='Microsoft.DotNet.DesktopRuntime.8'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='.NET Desktop Runtime 10'; id='Microsoft.DotNet.DesktopRuntime.10'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Visual C++ Redistributable (x64)'; id='Microsoft.VCRedist.2015+.x64'; source='winget'; category='AppDev'}
    [pscustomobject]@{name='Visual C++ Redistributable (x86)'; id='Microsoft.VCRedist.2015+.x86'; source='winget'; category='AppDev'}
)
if ($Action -eq 'Catalog') { return $catalog }

$local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
$winget = Join-Path $local 'Microsoft\WindowsApps\winget.exe'

function Test-BarqCommunitySource([string]$Json,[string]$Name) {
    try { $source = ConvertFrom-Json -InputObject $Json } catch { return $false }
    if ($source -isnot [pscustomobject]) { return $false }
    return $source.Name -ceq $Name -and $source.Type -ceq 'Microsoft.PreIndexed.Package' -and
        $source.Arg -ceq 'https://cdn.winget.microsoft.com/cache' -and
        $source.Identifier -ceq 'Microsoft.Winget.Source_8wekyb3d8bbwe' -and
        'StoreOrigin' -cin $source.TrustLevel
}

function Get-BarqInstallerRegistration {
    Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Where-Object PackageFamilyName -CEQ 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe'
}

function Test-BarqWinGetAlias {
    Test-Path -LiteralPath $winget -PathType Leaf
}

function Test-BarqNetworkAvailable {
    [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()
}

function Invoke-BarqWinGetProbe([string]$Arguments,[int]$TimeoutSeconds) {
    $launch = [Diagnostics.ProcessStartInfo]::new($winget,$Arguments)
    $launch.UseShellExecute = $false
    $launch.WorkingDirectory = [Environment]::SystemDirectory
    $launch.CreateNoWindow = $true
    $launch.RedirectStandardOutput = $true
    $launch.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($launch)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit($TimeoutSeconds * 1000)) {
            if (!$process.HasExited) { $process.Kill() }
            return [pscustomobject]@{exitCode=$null; output=''}
        }
        if (!$output.Wait(500)) { return [pscustomobject]@{exitCode=$null; output=''} }
        return [pscustomobject]@{exitCode=$process.ExitCode; output=$output.Result}
    } finally { $process.Dispose() }
}

if ($Action -eq 'Readiness') {
    if ($Id -or $BatchIds -or $ListPath -or $ReceiptPath) { throw 'Readiness takes no package IDs or paths.' }
    $readiness = [pscustomobject]@{client='WingetClientUnknown'; source='WingetSourceNotChecked'}
    try { $registration = @(Get-BarqInstallerRegistration) } catch { return $readiness }
    if (!$registration.Count) {
        $readiness.client = 'WingetInstallerUnregistered'
        return $readiness
    }
    try {
        if (!(Test-BarqWinGetAlias)) {
            $readiness.client = 'WingetAliasUnavailable'
            return $readiness
        }
        $version = Invoke-BarqWinGetProbe '--version' 3
        if ($version.exitCode -ne 0 -or $version.output.Trim() -notmatch '^v?\d+(?:\.\d+){1,3}(?:[-+][A-Za-z0-9.-]+)?$') {
            $readiness.client = 'WingetClientUnavailable'
            return $readiness
        }
    } catch {
        $readiness.client = 'WingetClientUnavailable'
        return $readiness
    }
    $readiness.client = 'WingetClientResponded'
    try {
        $source = Invoke-BarqWinGetProbe 'source export --name winget --disable-interactivity' 4
        $readiness.source = 'WingetSourceUnavailable'
        if ($source.exitCode -ne 0) { return $readiness }
        if (!(Test-BarqCommunitySource $source.output 'winget')) {
            $readiness.source = 'WingetSourceUnexpected'
            return $readiness
        }
        if (!(Test-BarqNetworkAvailable)) {
            $readiness.source = 'WingetSourceNoNetwork'
            return $readiness
        }
        $probe = Invoke-BarqWinGetProbe 'search --id 7zip.7zip --exact --source winget --disable-interactivity' 8
        $readiness.source = switch ($probe.exitCode) {
            0 { 'WingetSourceResponded' }
            -1978335162 { 'WingetSourceAgreementRequired' }
            default { 'WingetSourceUnavailable' }
        }
    } catch { $readiness.source = 'WingetSourceUnavailable' }
    return $readiness
}

if ($ReceiptPath -and $Action -notin 'Check','Install','InstallBatch','Uninstall') { throw 'This action does not create a WinGet run.' }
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
# A confirmed list installs unattended. A single app keeps its own installer window,
# which also serves apps whose installer cannot run silently.
$installMode = if ($Action -eq 'InstallBatch') {
    '--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity'
} else { @('--interactive') }

function Assert-BarqWinGetSource {
    if (!(Test-BarqWinGetAlias)) {
        throw 'WinGet is unavailable for this account. Install or enable Microsoft App Installer in Windows.'
    }
    $sourceJson = & $winget source export --name $sourceName --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw 'WinGet could not export the catalog source.' }
    if (!(Test-BarqCommunitySource ($sourceJson -join "`n") $sourceName)) {
        throw 'The configured WinGet source does not match the Microsoft community source. Review winget source list.'
    }
}

function Invoke-BarqCatalogCommand([string[]]$Arguments) {
    & $winget @Arguments | Out-Host
    return [int]$LASTEXITCODE
}

function Read-BarqInstalledState($Row,[string[]]$Selection) {
    $Row.listCode = Invoke-BarqCatalogCommand (@('list') + $Selection + '--disable-interactivity')
    $Row.installed = switch ($Row.listCode) {
        0 { 'Installed' }
        -1978335212 { 'Absent' }
        default { 'Unknown' }
    }
}

function Invoke-BarqTrackedPackage($Row,$Package) {
    $selection = @('--id',$Package.id,'--exact','--source',$Package.source)
    $desired = if ($Action -eq 'Uninstall') { 'Absent' } else { 'Installed' }
    $Row.outcome = 'Working'
    Save-BarqWinGetRun $ReceiptPath $run
    Read-BarqInstalledState $Row $selection
    if ($Action -eq 'Check') {
        $Row.outcome = if ($Row.installed -eq 'Unknown') { 'Unknown' } else { 'Checked' }
        return
    }
    if ($Row.installed -eq $desired) { $Row.outcome = 'AlreadySatisfied'; return }
    if ($run.retry -and $Row.installed -eq 'Unknown') { $Row.outcome = 'Unknown'; return }
    $Row.installed = 'Unknown'
    $Row.listCode = $null
    Save-BarqWinGetRun $ReceiptPath $run
    $Row.operationCode = if ($Action -eq 'Uninstall') {
        Invoke-BarqCatalogCommand (@('uninstall') + $selection + '--interactive')
    } else {
        Invoke-BarqCatalogCommand (@('install') + $selection + $installMode + '--no-upgrade')
    }
    $Row.outcome = if ($Row.operationCode -in 1641,3010,-1978334967,-1978334966,-1978334965) {'RestartRequired'}
        elseif ($Row.operationCode -in 1602,-1978334964,-1978335126) {'Cancelled'}
        elseif ($Row.operationCode -in 0,-1978335135,-1978334963) {'Unknown'}
        else {'Failed'}
    Save-BarqWinGetRun $ReceiptPath $run
    Read-BarqInstalledState $Row $selection
    if ($Row.outcome -eq 'Unknown' -and $Row.installed -eq $desired) {
        $Row.outcome = if ($Row.operationCode -eq 0) { 'Verified' } else { 'AlreadySatisfied' }
    } elseif ($Row.outcome -eq 'Unknown' -and $Row.installed -ne 'Unknown') { $Row.outcome = 'Failed' }
}

if ($ReceiptPath) {
    Import-Module (Join-Path $PSScriptRoot 'lib\Barq.WinGetRuns.psm1')
    $lock = $null
    $claimed = $false
    try {
        $lock = [IO.File]::Open((Join-Path (Split-Path -Parent $ReceiptPath) 'Operation.lock'),
            [IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        $run = Read-BarqWinGetRun $ReceiptPath $catalog.id
        if ($run.status -cne 'Queued' -or $run.action -cne $Action -or
            (($run.targets | Sort-Object) -join ',') -cne (($packages.id | Sort-Object) -join ',')) {
            throw 'WinGet run does not match the launching request.'
        }
        $claimed = $true
        $process = [Diagnostics.Process]::GetCurrentProcess()
        try { $run.workerStarted = $process.StartTime.ToUniversalTime().Ticks } finally { $process.Dispose() }
        $run.workerId = $PID
        $run.status = 'Running'
        Save-BarqWinGetRun $ReceiptPath $run
        Assert-BarqWinGetSource
        foreach ($package in $packages) {
            $row = $run.rows | Where-Object id -CEQ $package.id
            Write-Host "`n--- $($package.name) ---"
            try { Invoke-BarqTrackedPackage $row $package }
            catch {
                if ($row.outcome -eq 'Working') { $row.outcome = 'Unknown' }
                Write-Host $_.Exception.Message
            }
            Save-BarqWinGetRun $ReceiptPath $run
            if ($row.outcome -eq 'Cancelled') { $run.status = 'Cancelled'; break }
            if ($row.outcome -eq 'RestartRequired') { break }
        }
        if ($run.status -eq 'Running') { $run.status = 'Completed' }
    } catch {
        if (!$claimed) { throw }
        $run.status = 'Blocked'
        Write-Host $_.Exception.Message
    } finally {
        try { if ($claimed) { Save-BarqWinGetRun $ReceiptPath $run } }
        finally { if ($lock) { $lock.Dispose() } }
    }
    return $run
}

Assert-BarqWinGetSource
function Invoke-CatalogPackage($Package) {
    $selection = @('--id', $Package.id, '--exact', '--source', $Package.source)
    $installCode = 0
    $uninstallCode = $null
    if ($Action -in 'Install','InstallBatch') {
        & $winget install @selection @installMode --no-upgrade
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

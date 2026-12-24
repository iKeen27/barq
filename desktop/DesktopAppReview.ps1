#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('EdgeFeed','BraveBackground','EdgeStartupBoost','EdgeBackgroundApps','BraveBackgroundApps',
        'RemoveEdge','RemoveOneDrive','RemoveCopilot','RemoveRecall')][string]$Id,
    [ValidateSet('Inspect','Confirm')][string]$Action='Inspect',
    [ValidatePattern('^[A-F0-9]{64}$')][string]$Expected
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)

# Internal browser destinations are fixed, never supplied by the caller.
$browserRoutes = @{
    EdgeFeed = @{url='edge://newtab/'}
    BraveBackground = @{url='brave://newtab/'}
    EdgeStartupBoost = @{url='edge://settings/system'; policy='StartupBoostEnabled'}
    EdgeBackgroundApps = @{url='edge://settings/system'; policy='BackgroundModeEnabled'}
    BraveBackgroundApps = @{url='brave://settings/system'; policy='BackgroundModeEnabled'}
}
$route = $browserRoutes[$Id]

function Find-Browser([string]$Relative,[string]$Publisher) {
    foreach ($base in @(${env:ProgramFiles(x86)},$env:ProgramFiles,$env:LOCALAPPDATA)) {
        if (!$base) { continue }
        $path=Join-Path $base $Relative
        if (![IO.File]::Exists($path)) { continue }
        $signature=Get-AuthenticodeSignature -LiteralPath $path
        if ($signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match $Publisher) {
            $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash
            return @{state='Ready'; path=$path; digest=$digest}
        }
        return @{state='Unknown'}
    }
    return @{state='Missing'}
}

function Get-RegisteredApp([string]$Name) {
    $roots=@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
             'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
             'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
    $matchesFound=@(foreach ($root in $roots) {
        if (Test-Path -LiteralPath $root) {
            foreach ($key in Get-ChildItem -LiteralPath $root) {
                if ($key.GetValue('DisplayName') -ceq $Name) {Get-ItemProperty -LiteralPath $key.PSPath}
            }
        }
    })
    if (!$matchesFound.Count) {return @{state='Missing'}}
    if ($matchesFound.Count -ne 1) {return @{state='Unknown'}}
    $app=$matchesFound[0]
    if ($app.NoRemove -eq 1 -or $app.SystemComponent -eq 1 -or !$app.UninstallString) {return @{state='Blocked'}}
    if ($app.Publisher -ne 'Microsoft Corporation') {return @{state='Unknown'}}
    $command=[string]$app.UninstallString
    # Accept only machine MSI registrations confirmed independently by Windows Installer.
    if ($Name -eq 'Microsoft Edge' -and $app.WindowsInstaller -eq 1 -and
        $command -match '^MsiExec\.exe /X(\{[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}\})\z') {
        $code=$Matches[1]
        if ($app.PSChildName -ne $code -or $app.PSPath -notlike '*Registry::HKEY_LOCAL_MACHINE\SOFTWARE\*') {
            return @{state='Unknown'}
        }
        $installer=$null
        try {
            $installer=New-Object -ComObject WindowsInstaller.Installer
            if ($installer.ProductInfo($code,'AssignmentType') -ne '1' -or
                $installer.ProductInfo($code,'ProductName') -cne $Name -or
                $installer.ProductInfo($code,'Publisher') -cne 'Microsoft Corporation' -or
                $installer.ProductInfo($code,'VersionString') -cne $app.DisplayVersion) {return @{state='Unknown'}}
            $cache=$installer.ProductInfo($code,'LocalPackage')
            $base=[regex]::Escape([Environment]::GetFolderPath('Windows'))
            if ($cache -notmatch ('^'+$base+'\\Installer\\[0-9a-f]+\.msi\z')) {return @{state='WindowsOnly'}}
            $signature=Get-AuthenticodeSignature -LiteralPath $cache
            if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '^CN=Microsoft Corporation,') {
                return @{state='WindowsOnly'}
            }
            return @{state='Ready';path=(Join-Path ([Environment]::SystemDirectory) 'msiexec.exe');parameters=('/X'+$code+' /norestart');version=$app.DisplayVersion}
        } catch {return @{state='WindowsOnly'}}
        finally {if ($installer) {[void][Runtime.InteropServices.Marshal]::ReleaseComObject($installer)}}
    }
    if ($command -notmatch '^"([^"\r\n]+)"[ \t]+([^\r\n]+)\z') {return @{state='WindowsOnly'}}
    $path=$Matches[1]
    $parameters=($Matches[2] -replace '[ \t]+',' ').Trim(' ')
    $allowed=$false
    foreach ($folder in @('ProgramFiles','ProgramFilesX86')) {
        $base=[Environment]::GetFolderPath($folder)
        if (!$base) {continue}
        $prefix='^'+[regex]::Escape($base)
        if ($Name -eq 'Microsoft Edge') {
            $allowed=$path -match ($prefix+'\\Microsoft\\Edge\\Application\\\d+(?:\.\d+)+\\Installer\\setup\.exe$') -and
                $parameters -match '^--uninstall --msedge( --channel=stable)? --system-level( --verbose-logging)?$'
        } else {
            $allowed=$path -match ($prefix+'\\Microsoft OneDrive\\[0-9]+(?:\.[0-9]+)+(?:_[0-9]+)?\\OneDriveSetup\.exe\z') -and
                $parameters -match '^/uninstall( /allusers)?$'
        }
        if ($allowed) {break}
    }
    if (!$allowed) {return @{state='WindowsOnly'}}
    $signature=Get-AuthenticodeSignature -LiteralPath $path
    $publisher='^CN=Microsoft Corporation,'
    if ($Name -eq 'Microsoft OneDrive') {
        $publisher='^CN=(Microsoft Corporation,|Microsoft Windows, O=Microsoft Corporation,)'
    }
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch $publisher) {
        return @{state='Unknown'}
    }
    @{state='Ready';path=$path;parameters=$parameters}
}

function Get-Target {
    if ($route) {
        if ($route.url.StartsWith('edge://')) {
            return Find-Browser 'Microsoft\Edge\Application\msedge.exe' '^CN=Microsoft Corporation,'
        }
        return Find-Browser 'BraveSoftware\Brave-Browser\Application\brave.exe' '^CN="?Brave Software,? Inc\.'
    }
    switch ($Id) {
        'RemoveEdge' {Get-RegisteredApp 'Microsoft Edge'}
        'RemoveOneDrive' {Get-RegisteredApp 'Microsoft OneDrive'}
        'RemoveCopilot' {
            $apps=@(Get-AppxPackage -Name Microsoft.Copilot | Where-Object PackageFamilyName -eq 'Microsoft.Copilot_8wekyb3d8bbwe')
            if (!$apps.Count) {return @{state='Missing'}}
            if ($apps.Count -ne 1 -or $apps[0].NonRemovable) {return @{state='Blocked'}}
            @{state='Ready';package=$apps[0].PackageFullName}
        }
        'RemoveRecall' {
            $feature=Get-CimInstance Win32_OptionalFeature -Filter "Name='Recall'"
            if (!$feature -or $feature.InstallState -in 2,3) {return @{state='Missing'}}
            if ($feature.InstallState -ne 1) {return @{state='Unknown'}}
            @{state='Ready';path=(Join-Path ([Environment]::SystemDirectory) 'dism.exe');parameters='/Online /Disable-Feature /FeatureName:Recall /Remove /NoRestart'}
        }
    }
}

function Invoke-Target($Target) {
    if ($Target.state -eq 'WindowsOnly') {
        Start-Process 'ms-settings:appsfeatures'
        return 'WindowsOpened'
    }
    if ($Id -eq 'RemoveCopilot') {
        Remove-AppxPackage -Package $Target.package -ErrorAction Stop
    } elseif ($route) {
        Start-Process -FilePath $Target.path -ArgumentList $route.url
        return 'Opened'
    } else {
        $start=@{FilePath=$Target.path; ArgumentList=$Target.parameters; PassThru=$true; Wait=$true}
        if ($Id -eq 'RemoveRecall') {$start.Verb='RunAs'}
        $process=Start-Process @start
        if ($process.ExitCode -eq 3010) {return 'RestartRequired'}
        if ($Id -eq 'RemoveEdge' -and $process.ExitCode -ne 0) {
            $after=Get-Target
            if ($after.state -notin 'Ready','Blocked','WindowsOnly') {return 'Unverified'}
            # Edge can require the request to originate from Windows Settings.
            if ($process.ExitCode -eq 532 -and !$Target.version -and $after.state -eq 'Ready' -and
                $after.path -ceq $Target.path -and $after.parameters -ceq $Target.parameters) {
                try {
                    Start-Process 'ms-settings:appsfeatures' -ErrorAction Stop
                    return 'WindowsOpened'
                } catch {return 'EdgeRetained'}
            }
            return 'EdgeRetained'
        }
        if ($process.ExitCode -ne 0) {return 'Unverified'}
    }
    if ((Get-Target).state -eq 'Missing') {return 'Removed'}
    return 'Unverified'
}

try {$target=Get-Target} catch {$target=@{state='Unknown'}}
$identity="$Id|$($target.state)|$($target.path)|$($target.parameters)|$($target.package)"
if ($target.version) { $identity+="|$($target.version)" }
if ($route) { $identity+="|$($route.url)|$($target.digest)" }
$hash=[Security.Cryptography.SHA256]::Create()
try {$token=[BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity))).Replace('-','')}
finally {$hash.Dispose()}
if ($Action -eq 'Inspect') {
    $preview=@{current=('TweakApp'+$target.state);token=$token;options=@()}
    if ($route -and $route.policy) {
        . (Join-Path $PSScriptRoot 'DesktopPreferences.ps1')
        $vendor=if ($route.url.StartsWith('edge://')) {'Microsoft\Edge'} else {'BraveSoftware\Brave'}
        $preview.readings=@(foreach ($hive in 'HKLM','HKCU') {
            $key="$hive\SOFTWARE\Policies\$vendor"
            $scope=if ($hive -eq 'HKLM') {'Device'} else {'Account'}
            $mandatory=Read-PreferenceValue $key $route.policy
            @{label="TweakBrowser$($scope)Policy";value="TweakReview$mandatory"}
            if ($vendor -eq 'Microsoft\Edge') {
                $recommended=Read-PreferenceValue "$key\Recommended" $route.policy
                @{label="TweakBrowser$($scope)Default";value="TweakReview$recommended"}
            }
        })
    }
    $preview | ConvertTo-Json -Depth 4 -Compress
} else {
    if ($Expected -cne $token -or $target.state -notin 'Ready','WindowsOnly') {throw 'Refresh the application status.'}
    $result=Invoke-Target $target
    @{status=('TweakApp'+$result)} | ConvertTo-Json -Compress
}

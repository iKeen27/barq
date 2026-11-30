#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Inspect','Disable','Restore')][string]$Action='Inspect',
    [string]$ExpectedVersion
)

$ErrorActionPreference = 'Stop'
$module = Join-Path $PSScriptRoot 'lib\Barq.XboxStartup.psm1'
Import-Module $module
$family = 'Microsoft.GamingApp_8wekyb3d8bbwe'
$taskId = 'Xbox.App.Tasks.FullTrustComponent'
$path = "Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\$family\$taskId"
$hive = [Microsoft.Win32.Registry]::CurrentUser
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq\XboxStartupRecovery'
$hasRecovery = [IO.File]::Exists((Join-Path $root 'Original.bin'))
$result = [ordered]@{state='XboxStartupUnknown'; version=$null; registered=$false; canDisable=$false; canRestore=$false; hasRecovery=$hasRecovery}
try {
    $packages = @(Get-AppxPackage -Name Microsoft.GamingApp | Where-Object PackageFamilyName -CEQ $family)
    if (!$packages.Count) {
        $result.state = 'XboxStartupNotInstalled'
    } elseif ($packages.Count -eq 1) {
        $package = $packages[0]
        $result.version = [string]$package.Version
        $manifest = Get-AppxPackageManifest -Package $package.PackageFullName
        $tasks = $manifest.SelectNodes("//*[local-name()='Extension' and @Category='windows.startupTask']/*[local-name()='StartupTask' and @TaskId='$taskId']")
        if ($tasks.Count -eq 1) {
            $result.registered = $true
            $result.state = Read-BarqXboxState $hive $path
        }
    }
} catch {
    $result.state = 'XboxStartupUnknown'
}
$build = 0
try { $build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild) } catch {}
$result.canDisable = $build -ge 22000 -and $result.registered -and $result.state -ceq 'XboxStartupOn' -and !$hasRecovery
$result.canRestore = $build -ge 22000 -and $result.registered -and $hasRecovery -and
    $result.state -cin 'XboxStartupOn','XboxStartupOffByUser'
if ($Action -eq 'Inspect') { return [pscustomobject]$result }
if ($Action -eq 'Disable' -and (!$ExpectedVersion -or $result.version -cne $ExpectedVersion -or !$result.canDisable)) {
    return [pscustomobject]@{status='XboxStartupChanged'}
}
if ($Action -eq 'Restore' -and !$result.canRestore) {
    return [pscustomobject]@{status=$(if ($hasRecovery) {'XboxStartupChanged'} else {'XboxStartupNoRecovery'})}
}
if ($PSCmdlet.ShouldProcess('Xbox app startup for the current Windows account',$Action)) {
    $operation = @{Action=$Action; Hive=$hive; KeyPath=$path; RecoveryRoot=$root; RecoveryFiles=@($PSCommandPath,$module)}
    [pscustomobject]@{status=(Invoke-BarqXboxStartup @operation)}
}

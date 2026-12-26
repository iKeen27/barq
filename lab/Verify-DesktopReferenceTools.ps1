#requires -Version 5.1
# Synthetic packages and recovery paths only. Never launch a destination.
$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
$stage=Join-Path $project ('.verification\reference-' + [guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$stage\lib"
Copy-Item "$project\lib\Barq.Tweaks.psd1" "$stage\lib"
Copy-Item "$project\desktop\DesktopAppRemoval.ps1" $stage
$engine="$stage\DesktopTweaks.ps1"
Set-Content "$stage\RegistryTweaks.ps1" 'param($Scope) if (!$recovered) { @{} } elseif ($Scope -eq ''Machine'') { @{LongPaths=@{hasRecovery=$true};Wpbt=@{hasRecovery=$false}} } else { @{MenuDelay=@{hasRecovery=$true}} }'
$source=Get-Content "$project\desktop\DesktopTweaks.ps1" -Raw -Encoding UTF8
$source=$source.Replace("[Environment]::GetFolderPath('LocalApplicationData')",'$stage')
if ($source.Contains('GetFolderPath')) { throw 'Unexpected profile access' }
Set-Content -LiteralPath $engine -Value $source -Encoding UTF8
function Assert-Equal($actual,$wanted) {
    if ($actual -cne $wanted) { throw "Expected $wanted, got $actual" }
}
function Get-AppxPackage {
    [CmdletBinding()]param($Name,$PackageTypeFilter)
    if ($deny) { throw 'Access denied' }
    if ($Name -eq 'MicrosoftWindows.Client.WebExperience') {
        return @{PackageFamilyName=$family}
    }
    if ($PackageTypeFilter -ne 'Main') { throw 'Wrong package type' }
    foreach ($name in 'User.App','User.App','Clipchamp.Clipchamp','System.App','Protected.App','Resource.App','Framework.App','Bad/Name') {
        [pscustomobject]@{Name=$name; NonRemovable=($name -eq 'Protected.App'); IsFramework=($name -eq 'Framework.App')
            IsResourcePackage=($name -eq 'Resource.App'); SignatureKind=$(if ($name -eq 'System.App') {'System'} else {'Store'})
            InstallLocation='private path'}
    }
}
$catalog=& $engine -Action Catalog | ConvertFrom-Json
Assert-Equal @($catalog.Id | Sort-Object -Unique).Count 156
Assert-Equal $catalog.Count 156
$hostSource=Get-Content "$project\desktop\host\AppsOperations.cs" -Raw
Assert-Equal $hostSource.Contains('"ShutUpPublisher" => "https://www.oo-software.com/en/shutup10"') $true
Assert-Equal $hostSource.Contains('"InstalledApps" => "ms-settings:appsfeatures"') $true
foreach ($lang in 'en','ar') {
    $locale=Get-Content "$project\ui\$lang.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($entry in $catalog) {
        $keys=@($entry.Label,"TweakHover$($entry.Id)",$entry.Scope)
        if ($entry.Id -in 'AppxRemoval','WidgetsPackage','ShutUp10','ExplorerHome','ExplorerGallery') {
            $keys+=$entry.Warning
            $keys+=$entry.Label+'Open'
        }
        foreach ($key in $keys) { if (!$locale.$key) { throw "Missing $lang $key" } }
    }
}
function Inspect-Row($rowId) { & $engine -Action Inspect -Id $rowId | ConvertFrom-Json }
$family='MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy'
$result=Inspect-Row AppxRemoval
Assert-Equal ($result.packages -join ',') 'Clipchamp.Clipchamp,User.App'
Assert-Equal ($result.removable -join ',') 'Clipchamp.Clipchamp'
Assert-Equal $result.readings[0].value 'Value:2'
Assert-Equal (Inspect-Row WidgetsPackage).readings[0].value TweakReviewInstalled
$family='MicrosoftWindows.Client.WebExperience_other'
Assert-Equal (Inspect-Row WidgetsPackage).readings[0].value TweakReviewAbsent
$deny=$true
foreach ($id in 'AppxRemoval','WidgetsPackage','ShutUp10') {
    if ($id -ne 'ShutUp10') { Assert-Equal (Inspect-Row $id).readings[0].value TweakReviewUnknown }
    foreach ($action in 'Apply','Restore') {
        Assert-Equal (& $engine -Action $action -Id $id | ConvertFrom-Json).status TweakUnavailable
    }
}
Assert-Equal (& $engine -Action RecoverySelection) '[]'
foreach ($path in 'ShellRecovery\ExplorerHome\Original.bin','GameModeRecovery\AbsentOriginal.bin',
    'PowerPlanRecovery\SelectedPlanOriginal.bin','GamingRecovery\Mpo\Original.bin','XboxStartupRecovery\Original.bin',
    'ShellRecovery\ExplorerGallery\Restored-old.bin','RemoveEdgeRecovery\Original.bin') {
    $null=New-Item -ItemType File -Path "$stage\Barq\$path" -Force
}
$recovered=$true
$ids=& $engine -Action RecoverySelection | ConvertFrom-Json
Assert-Equal (($ids | Sort-Object) -join ',') 'ExplorerHome,GameMode,LongPaths,MenuDelay,Mpo,PowerPlans,XboxStartup'
'PASS: 156 unique entries, EN/AR, package filters, publisher destination, six rejected writes and backup selection.'

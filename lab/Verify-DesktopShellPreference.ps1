#requires -Version 5.1
# Replace every Registry access in the staged source before invoking it.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $root ('.verification\shell-' + [guid]::NewGuid().ToString('N'))
$package = "$stage\portable"
$null = New-Item -ItemType Directory -Path "$package\lib"
Copy-Item "$root\lib\Barq.Tweaks.psd1" "$package\lib"
Copy-Item "$root\desktop\DesktopTweaks.ps1" $package
$source = Get-Content "$root\desktop\DesktopShellPreference.ps1" -Raw
$source = $source -replace '(?s)function Read-BatteryEnvironment \{.*?\r?\n\}', 'function Read-BatteryEnvironment { $simBattery }'
if ($source.Contains('System.Windows.Forms')) { throw 'Battery fixture isolation failed.' }
$source = $source.Replace("[Environment]::GetFolderPath('LocalApplicationData')",'$stage')
$source = $source -replace '(?m)^\$machine = .*', '$machine = "fixture"'
$source = $source.Replace('[Microsoft.Win32.Registry]::CurrentUser','$fakeHive')
$source = $source.Replace('[Microsoft.Win32.Registry]::LocalMachine','$fakeDevice')
if ($source -match 'GetFolderPath|Microsoft.Win32.Registry|HKLM:|HKCU:') { throw 'Fixture isolation failed.' }
Set-Content "$package\DesktopShellPreference.ps1" $source -Encoding UTF8
$fakeHive = [pscustomobject]@{ values=@{}; kind='DWord'; paths=@{}; failName='' }
$fakeDevice = [pscustomobject]@{ policies=@{}; denied=$false }
$fakeHive | Add-Member NoteProperty policies @{}
$fakeHive | Add-Member NoteProperty panes @{}
$fakeHive | Add-Member ScriptMethod OpenSubKey {
    param($path)
    if ($path -like 'Software\Classes\CLSID\*') { return $this.panes[$path] }
    if ($path -match '\\Policies\\') { return $this.policies[$path] }
    $this
}
$fakeDevice | Add-Member ScriptMethod OpenSubKey {
    param($path)
    if ($this.denied) { throw 'Access denied' }
    $this.policies[$path]
}
$policy = [pscustomobject]@{ name=''; value=1 }
$policy | Add-Member ScriptMethod GetValueNames { @($this.name) }
$policy | Add-Member ScriptMethod GetValueKind { 'DWord' }
$policy | Add-Member ScriptMethod GetValue { $this.value }
$policy | Add-Member ScriptMethod Dispose {}
$fakeHive | Add-Member ScriptMethod CreateSubKey {
    param($path)
    $this.paths[$path]=$true
    if ($path -like 'Software\Classes\CLSID\*') { return $this.panes[$path] }
    $this
}
$fakeHive | Add-Member ScriptMethod GetValueNames { @($this.values.Keys) }
$fakeHive | Add-Member ScriptMethod GetValueKind { param($name) $this.kind }
$fakeHive | Add-Member ScriptMethod GetValue { param($name) $this.values[$name] }
$fakeHive | Add-Member ScriptMethod SetValue {
    param($name,$value,$kind)
    if ($name -eq $this.failName) { throw 'Simulated failure' }
    if ($name -in 'WindowArrangementActive','Flags','FolderType') {
        if ($kind -ne 'String' -or $value -isnot [string]) { throw 'Expected REG_SZ' }
    } elseif ($kind -ne 'DWord') { throw 'Wrong type' }
    $this.values[$name]=$value
}
$fakeHive | Add-Member ScriptMethod DeleteValue { param($name,$ignore) $this.values.Remove($name) }
$fakeHive | Add-Member ScriptMethod Flush {}
$fakeHive | Add-Member ScriptMethod Dispose {}
function Assert-Equal($actual,$wanted) { if ($actual -cne $wanted) { throw "Expected $wanted, got $actual" } }
$engine = "$package\DesktopTweaks.ps1"
function Read-Preview { & $engine -Action Inspect -Id $item.Id | ConvertFrom-Json }
$catalog = & $engine -Action Catalog | ConvertFrom-Json
$items = @($catalog | Where-Object Engine -EQ ShellPreference)
Assert-Equal $items.Count 20
$classicNames = @{ExplorerExtensions='Extensions';ExplorerHiddenItems='HiddenItems';TaskbarAlignment='TaskbarAlignment';TaskView='TaskView'}
$classicFolder = New-Item -ItemType Directory -Path "$stage\Barq\ExplorerOptionsRecovery" -Force
Assert-Equal ($catalog | Where-Object Id -EQ AdvertisingId).Engine Registry
$names = 'SubscribedContent-338393Enabled','SubscribedContent-353694Enabled','SubscribedContent-353696Enabled'
$cases = @{
    ExplorerExtensions=@('HideFileExt','ExplorerShow',0,1)
    ExplorerHiddenItems=@('Hidden','ExplorerShow',1,2)
    TaskbarAlignment=@('TaskbarAl','ExplorerCenter',1,0)
    TaskView=@('ShowTaskViewButton','ExplorerHide',0,1)
    EndTask=@('TaskbarEndTask','On',1,0)
    BatteryPercentage=@('IsBatteryPercentageEnabled','On',1,0)
    AlwaysShowScrollbars=@('DynamicScrollbars','On',0,1)
    ExplorerStartup=@('LaunchTo','TweakShellPC',1,2)
    TaskbarSearch=@('SearchboxTaskbarMode','TweakSearchLabel',3,2)
    StartRecommendations=@('Start_IrisRecommendations','Off',0,1)
    AppLaunchTracking=@('Start_TrackProgs','Off',0,1)
    PersonalizedOffers=@('TailoredExperiencesWithDiagnosticDataEnabled','Off',0,1)
    SettingsSuggestedContent=@($names[0],'Off',0,1)
}
$restrictions = @{
    ExplorerExtensions=@($fakeHive,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoFolderOptions',1)
    ExplorerHiddenItems=@($fakeDevice,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoFolderOptions',1)
    TaskbarAlignment=@($fakeHive,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','TaskbarLockAll',1)
    TaskView=@($fakeDevice,'Software\Policies\Microsoft\Windows\Explorer','HideTaskViewButton',0)
    TaskbarSearch=@($fakeDevice,'Software\Policies\Microsoft\Windows\Windows Search','SearchOnTaskbarMode',0)
    StartRecommendations=@($fakeHive,'Software\Policies\Microsoft\Windows\Explorer','HideRecommendedSection',1)
    AppLaunchTracking=@($fakeHive,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoInstrumentation',1)
    EndTask=@($fakeDevice,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoSetTaskbar',1)
    BatteryPercentage=@($fakeHive,'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer','HideSCAPower',1)
    PersonalizedOffers=@($fakeHive,'Software\Policies\Microsoft\Windows\CloudContent','DisableTailoredExperiencesWithDiagnosticData',1)
    SettingsSuggestedContent=@($fakeHive,'Software\Policies\Microsoft\Windows\CloudContent','DisableWindowsSpotlightOnSettings',1)
}
$item = $items | Where-Object Id -EQ BatteryPercentage
$simBattery = @{status=1;build='26100';revision=7019;client='Client'}
$supported = Read-Preview
Assert-Equal $supported.options.Count 2
foreach ($status in 128,255,16) {
    $simBattery.status=$status
    $blocked=Read-Preview
    Assert-Equal $blocked.options.Count 0
    Assert-Equal $blocked.reason $(if ($status -eq 128) {'TweakBatteryMissing'} else {'TweakBatteryUnknown'})
    Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice On -Expected $supported.token | ConvertFrom-Json).status TweakExternalChange
}
$simBattery.status=9
$simBattery.revision=7018
Assert-Equal (Read-Preview).reason TweakBatteryBuild
$simBattery.revision=7019
$simBattery.build='26200'
$simBattery.client='Server'
Assert-Equal (Read-Preview).reason TweakBatteryBuild
$simBattery.client='Client'
Assert-Equal (Read-Preview).options.Count 2
foreach ($item in $items | Where-Object Id -NotIn 'WindowsColors','WindowSnapping','StickyKeys','ExplorerHome','ExplorerGallery','StorageSense','FolderDiscovery') {
    Assert-Equal $item.Tier Direct
    $name,$desired,$number,$other = $cases[$item.Id]
    $initial = Read-Preview
    Assert-Equal $initial.current ExplorerDefault
    if ($item.Id -eq 'TaskbarSearch') {
        Assert-Equal $initial.options.Count 4
        foreach ($label in 'ExplorerHide','TweakSearchIcon','TweakSearchBox','TweakSearchLabel') {
            $fakeHive.values[$name] = [array]::IndexOf(@('ExplorerHide','TweakSearchIcon','TweakSearchBox','TweakSearchLabel'),$label)
            Assert-Equal (Read-Preview).current $label
            Assert-Equal (Read-Preview).options.Count 3
        }
        $fakeHive.values.Remove($name)
        $fakeDevice.denied=$true
        Assert-Equal (Read-Preview).reason TweakShellPolicyUnknown
        Assert-Equal (Read-Preview).options.Count 0
        $fakeDevice.denied=$false
        $policy.name='ConfigureSearchOnTaskbarMode'
        $fakeDevice.policies['Software\Microsoft\PolicyManager\current\device\Search']=$policy
        Assert-Equal (Read-Preview).reason TweakShellManaged
        $fakeDevice.policies.Clear()
    } else { Assert-Equal $initial.options.Count 2 }
    foreach ($language in 'en','ar') {
        $locale = Get-Content "$root\ui\$language.json" -Encoding UTF8 -Raw | ConvertFrom-Json
        foreach ($key in @($item.Label,$item.Restart,$item.Warning,$item.Scope,"TweakHover$($item.Id)",'TweakShellInvalid','TweakShellManaged','TweakShellPolicyUnknown') + $initial.options.label) {
            if (!$locale.$key) { throw "Missing $key" }
        }
    }
    $params = @{Id=$item.Id;Action='Apply';Expected=$initial.token;Choice=$desired}
    if ($classicNames.ContainsKey($item.Id)) {
        $classicFile = Join-Path $classicFolder.FullName "$($classicNames[$item.Id]).bin"
        [IO.File]::WriteAllText($classicFile,'legacy fixture')
        Assert-Equal (Read-Preview).reason TweakShellLegacyRecovery
        Assert-Equal (Read-Preview).options.Count 0
        Assert-Equal (& $engine @params | ConvertFrom-Json).status TweakExternalChange
        Assert-Equal ([IO.File]::ReadAllText($classicFile)) 'legacy fixture'
        [IO.File]::Move($classicFile,"$classicFile.archived")
    }
    if ($restrictions[$item.Id]) {
        $hive,$path,$policyName,$policyValue=$restrictions[$item.Id]
        $policy.name=$policyName
        $policy.value=$policyValue
        $hive.policies[$path]=$policy
        $blocked=Read-Preview
        Assert-Equal $blocked.options.Count 0
        # These policies turn the feature off, so the preview says the goal is already reached.
        Assert-Equal $blocked.reason $(if ($item.Id -in 'AppLaunchTracking','PersonalizedOffers','SettingsSuggestedContent') {'TweakPolicyOff'} else {'TweakShellManaged'})
        Assert-Equal (& $engine @params | ConvertFrom-Json).status TweakExternalChange
        $hive.policies.Clear()
    }
    $fakeHive.values[$name]=$other
    Assert-Equal (& $engine @params | ConvertFrom-Json).status TweakExternalChange
    $fakeHive.kind='String'
    Assert-Equal (Read-Preview).options.Count 0
    $fakeHive.kind='DWord'
    if ($item.Id -eq 'SettingsSuggestedContent') {
        $fakeHive.values[$names[1]]=0
        $mixed = Read-Preview
        Assert-Equal $mixed.current TweakShellMixed
        $fakeHive.values[$names[1]]=1
        $params.Expected=$mixed.token
        Assert-Equal (& $engine @params | ConvertFrom-Json).status TweakExternalChange
        $fakeHive.failName=$names[1]
        $params.Expected=(Read-Preview).token
        try { & $engine @params; throw 'Expected simulated failure' }
        catch { if ($_.Exception.Message -notlike '*Simulated failure*' -or $_.Exception.Message -like 'Expected*') { throw } }
        $fakeHive.failName=''
        Assert-Equal $fakeHive.values[$names[0]] 1
        Assert-Equal (& $engine -Id $item.Id -Action Restore -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerRestored
        $fakeHive.values[$names[1]]=0
    }
    $before=Read-Preview
    $params.Expected=$before.token
    Assert-Equal (& $engine @params | ConvertFrom-Json).status ExplorerApplied
    Assert-Equal $fakeHive.values[$name] $number
    $saved = Read-Preview
    Assert-Equal $saved.canRestore $true
    Assert-Equal $saved.original $before.current
    if ($restrictions[$item.Id]) {
        $hive.policies[$path]=$policy
        $blocked=Read-Preview
        Assert-Equal $blocked.canRestore $false
        Assert-Equal (& $engine -Id $item.Id -Action Restore -Expected $blocked.token | ConvertFrom-Json).status TweakUnavailable
        $hive.policies.Clear()
    }
    Assert-Equal $saved.options.Count 0
    $fakeHive.values[$name]=99
    Assert-Equal (Read-Preview).canRestore $false
    Assert-Equal (& $engine -Id $item.Id -Action Restore -Expected $saved.token | ConvertFrom-Json).status TweakExternalChange
    $fakeHive.values[$name]=$number
    Assert-Equal (& $engine -Id $item.Id -Action Restore -Expected $saved.token | ConvertFrom-Json).status ExplorerRestored
    Assert-Equal $fakeHive.values[$name] $other
    if ($item.Id -eq 'SettingsSuggestedContent') {
        Assert-Equal $fakeHive.values[$names[1]] 0
        Assert-Equal $fakeHive.values.ContainsKey($names[2]) $false
        $fakeHive.values.Remove($names[1])
    }
    $fakeHive.values.Remove($name)
    $params.Expected=$initial.token
    Assert-Equal (& $engine @params | ConvertFrom-Json).status ExplorerApplied
    Assert-Equal (Read-Preview).original ExplorerDefault
    $recordPath = "$stage\Barq\ShellRecovery\$($item.Id)\Original.bin"
    $valid = [IO.File]::ReadAllBytes($recordPath)
    [IO.File]::WriteAllBytes($recordPath,[byte[]](1,2,3))
    Assert-Equal (Read-Preview).reason TweakShellInvalid
    Assert-Equal (Read-Preview).canRestore $false
    [IO.File]::WriteAllBytes($recordPath,$valid)
}
foreach ($item in $items | Where-Object Id -In 'WindowSnapping','StickyKeys') {
    Assert-Equal $item.Tier Direct
    foreach ($language in 'en','ar') {
        $locale = Get-Content "$root\ui\$language.json" -Encoding UTF8 -Raw | ConvertFrom-Json
        foreach ($key in $item.Label,$item.Restart,$item.Warning,"TweakHover$($item.Id)",'TweakStickyUnavailable','On','Off') {
            if (!$locale.$key) { throw "Missing $key" }
        }
    }
    $sticky = $item.Id -eq 'StickyKeys'
    $name = if ($sticky) { 'Flags' } else { 'WindowArrangementActive' }
    $absent = Read-Preview
    if ($sticky) {
        Assert-Equal $absent.options.Count 0
        Assert-Equal $absent.reason TweakStickyUnavailable
    } else { Assert-Equal $absent.options.Count 2 }
    $fakeHive.kind='DWord'
    $fakeHive.values[$name]=1
    Assert-Equal (Read-Preview).options.Count 0
    $fakeHive.kind='String'
    foreach ($invalid in '01','-1','514',' 1','0x1','') {
        $fakeHive.values[$name]=$invalid
        Assert-Equal (Read-Preview).options.Count 0
    }
    $off = if ($sticky) { '506' } else { '0' }
    $on = if ($sticky) { '507' } else { '1' }
    $fakeHive.values[$name]=$off
    $preview = Read-Preview
    Assert-Equal $preview.current Off
    Assert-Equal $preview.options.Count 1
    $params=@{Action='Apply';Id=$item.Id;Choice='On';Expected=$preview.token}
    if ($sticky) {
        $fakeHive.values[$name]='510'
        Assert-Equal (& $engine @params | ConvertFrom-Json).status TweakExternalChange
        $fakeHive.values[$name]=$off
    }
    Assert-Equal (& $engine @params | ConvertFrom-Json).status ExplorerApplied
    Assert-Equal $fakeHive.values[$name] $on
    $saved=Read-Preview
    Assert-Equal $saved.current On
    Assert-Equal $saved.original Off
    if ($sticky) {
        $fakeHive.values[$name]='511'
        Assert-Equal (Read-Preview).canRestore $false
        $fakeHive.values[$name]=$on
    }
    Assert-Equal (& $engine -Action Restore -Id $item.Id -Expected $saved.token | ConvertFrom-Json).status ExplorerRestored
    Assert-Equal $fakeHive.values[$name] $off
    if ($sticky) { $fakeHive.values[$name]='511' } else { $fakeHive.values.Remove($name) }
    Assert-Equal (& $engine -Action Apply -Id $item.Id -Choice Off -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerApplied
    Assert-Equal (Read-Preview).current Off
}
$panes = @{
    ExplorerHome='Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}'
    ExplorerGallery='Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}'
}
$pin='System.IsPinnedToNameSpaceTree'
$fakeHive.kind='DWord'
foreach ($item in $items | Where-Object Id -In 'ExplorerHome','ExplorerGallery') {
    $path=$panes[$item.Id]
    Assert-Equal (Read-Preview).reason TweakPaneUnavailable
    $fakeDevice.policies[$path]=$policy
    $pane=$fakeHive.psobject.Copy()
    $pane.values=@{Other=25}
    $fakeHive.panes[$path]=$pane
    if ($item.Id -eq 'ExplorerGallery') { $pane.values[$pin]=1 }
    $fakeHive.values.NavPaneShowAllFolders=1
    Assert-Equal (Read-Preview).reason TweakPaneAllFolders
    $fakeHive.values.Remove('NavPaneShowAllFolders')
    $before=Read-Preview
    Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice ExplorerHide -Expected $before.token | ConvertFrom-Json).status ExplorerApplied
    Assert-Equal $pane.values[$pin] 0
    Assert-Equal (Read-Preview).canRestore $true
}
$item=$items | Where-Object Id -eq StorageSense
foreach ($language in 'ar','en') {
    $locale=Get-Content "$root\ui\$language.json" -Encoding UTF8 -Raw | ConvertFrom-Json
    foreach ($key in 'TweakBatteryBuild','TweakBatteryMissing','TweakBatteryUnknown','TweakStorageAlreadyOff','TweakStorageConfirmRestore','TweakTemplateCustom','TweakTemplateAlreadySet',
        'TweakReviewGeneric','TweakReviewOther','TweakEssentialFolderDiscoveryOpen','TweakEssentialFolderDiscoveryGuide','TweakMaintenanceStorageSenseGuide') {
        if (!$locale.$key) { throw "Missing $language $key" }
    }
}
$fakeHive.values['01']=1
$fakeHive.values['2048']=30
$before=Read-Preview
Assert-Equal $before.options.Count 1
Assert-Equal $before.options[0].value Off
$policy.name='AllowStorageSenseGlobal'
$policy.value=0
$fakeDevice.policies['Software\Policies\Microsoft\Windows\StorageSense']=$policy
Assert-Equal (Read-Preview).reason TweakShellManaged
Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice Off -Expected $before.token | ConvertFrom-Json).status TweakExternalChange
$fakeDevice.policies.Clear()
$fakeHive.values['01']=0
Assert-Equal (Read-Preview).reason TweakStorageAlreadyOff
$fakeHive.values.Remove('01')
Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice On -Expected (Read-Preview).token | ConvertFrom-Json).status TweakUnavailable
Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice Off -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerApplied
Assert-Equal (& $engine -Id $item.Id -Action Restore -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerRestored
Assert-Equal $fakeHive.values.ContainsKey('01') $false
$fakeHive.values['01']=1
Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice Off -Expected $before.token | ConvertFrom-Json).status ExplorerApplied
Assert-Equal $fakeHive.values['01'] 0
$item=$items | Where-Object Id -eq FolderDiscovery
$fakeHive.kind='String'
$fakeHive.values.FolderType='Pictures'
Assert-Equal (Read-Preview).reason TweakTemplateCustom
Assert-Equal (Read-Preview).options.Count 0
$fakeHive.values.FolderType='NotSpecified'
Assert-Equal (Read-Preview).reason TweakTemplateAlreadySet
$fakeHive.values.Remove('FolderType')
Assert-Equal (& $engine -Id $item.Id -Action Apply -Choice TweakReviewGeneric -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerApplied
Assert-Equal $fakeHive.values.FolderType NotSpecified
$fakeHive.values.FolderType='Videos'
Assert-Equal (Read-Preview).canRestore $false
$fakeHive.values.FolderType='NotSpecified'
$item = $items | Where-Object Id -eq WindowsColors
Assert-Equal $item.Tier Direct
$fakeHive.kind='DWord'
$colors=@{ColorsDark='00';ColorsLight='11';TweakDarkWindows='01';TweakDarkApps='10'}
$states=$colors.Clone()
$states.ExplorerDefault='--'
$states.TweakDarkWindowsOnly='0-'
$states.TweakLightWindowsOnly='1-'
$states.TweakDarkAppsOnly='-0'
$states.TweakLightAppsOnly='-1'
foreach ($language in 'ar','en') {
    $locale=Get-Content "$root\ui\$language.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($key in @($item.Label,$item.Warning,'TweakHoverWindowsColors','TweakShellLegacyRecovery') + @($states.Keys)) {
        if (!$locale.$key) { throw "Missing $key" }
    }
}
$colorNames='SystemUsesLightTheme','AppsUseLightTheme'
function Set-FixtureColors($pair) {
    for ($i=0;$i -lt 2;$i++) {
        if ($pair[$i] -eq '-') { $fakeHive.values.Remove($colorNames[$i]) }
        else { $fakeHive.values[$colorNames[$i]]=[int][string]$pair[$i] }
    }
}
$legacyColors=New-Item -ItemType Directory -Path "$stage\Barq\WindowsColorsRecovery"
[IO.File]::WriteAllText("$legacyColors\Original.bin",'classic')
Assert-Equal (Read-Preview).reason TweakShellLegacyRecovery
[IO.File]::Move("$legacyColors\Original.bin","$legacyColors\Archived.bin")
$policy.name='NoDispAppearancePage'
$policy.value=1
$fakeHive.policies['Software\Microsoft\Windows\CurrentVersion\Policies\System']=$policy
Assert-Equal (Read-Preview).reason TweakShellManaged
$fakeHive.policies.Clear()
$fakeHive.values.AppsUseLightTheme=2
Assert-Equal (Read-Preview).options.Count 0
Set-FixtureColors '--'
$fakeHive.failName='AppsUseLightTheme'
try { & $engine -Id WindowsColors -Action Apply -Expected (Read-Preview).token -Choice ColorsDark; throw 'Expected failure' }
catch { if ($_.Exception.Message -notlike '*Simulated failure*') { throw } }
$fakeHive.failName=''
Assert-Equal (Read-Preview).current ExplorerDefault
Assert-Equal (& $engine -Id WindowsColors -Action Restore -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerRestored
foreach ($original in $states.Keys) {
    Set-FixtureColors $states[$original]
    $initial=Read-Preview
    Assert-Equal $initial.current $original
    Assert-Equal $initial.options.Count (4 - [int]$colors.ContainsKey($original))
    foreach ($option in $initial.options) {
        Assert-Equal (& $engine -Id WindowsColors -Action Apply -Choice $option.value -Expected $initial.token | ConvertFrom-Json).status ExplorerApplied
        $saved=Read-Preview
        Assert-Equal $saved.current $option.label
        Assert-Equal $saved.original $original
        Assert-Equal "$($fakeHive.values.SystemUsesLightTheme)$($fakeHive.values.AppsUseLightTheme)" $colors[$option.value]
        Assert-Equal (& $engine -Id WindowsColors -Action Restore -Expected $saved.token | ConvertFrom-Json).status ExplorerRestored
        Assert-Equal (Read-Preview).current $original
    }
}
Set-FixtureColors '-1'
Assert-Equal (& $engine -Id WindowsColors -Action Apply -Choice ColorsDark -Expected (Read-Preview).token | ConvertFrom-Json).status ExplorerApplied
Set-FixtureColors '01'
Assert-Equal (Read-Preview).canRestore $false
Set-FixtureColors '00'
$simBattery.status=128
Rename-Item -LiteralPath $package -NewName 'moved'
foreach ($item in $items) {
    $fakeHive.kind = if ($item.Id -in 'WindowSnapping','StickyKeys','FolderDiscovery') { 'String' } else { 'DWord' }
    $helper = "$stage\Barq\ShellRecovery\$($item.Id)\DesktopShellPreference.ps1"
    Assert-Equal (& $helper -Id $item.Id -Action Restore -Confirm:$false).status ExplorerRestored
    if ($item.Id -eq 'WindowsColors') {
        Assert-Equal $fakeHive.values.ContainsKey('SystemUsesLightTheme') $false
        Assert-Equal $fakeHive.values.AppsUseLightTheme 1
        continue
    }
    if ($item.Id -eq 'StorageSense') {
        Assert-Equal $fakeHive.values['01'] 1
        Assert-Equal $fakeHive.values['2048'] 30
        continue
    }
    if ($item.Id -eq 'FolderDiscovery') { Assert-Equal $fakeHive.values.ContainsKey('FolderType') $false; continue }
    if ($panes[$item.Id]) {
        $values=$fakeHive.panes[$panes[$item.Id]].values
        Assert-Equal $values.Other 25
        if ($item.Id -eq 'ExplorerGallery') { Assert-Equal $values[$pin] 1 }
        else {
            Assert-Equal $values.ContainsKey($pin) $false
            Assert-Equal $fakeHive.panes[$panes.ExplorerGallery].values[$pin] 0
        }
        continue
    }
    if ($item.Id -eq 'StickyKeys') { Assert-Equal $fakeHive.values.Flags '511'; continue }
    if ($item.Id -eq 'WindowSnapping') { Assert-Equal $fakeHive.values.ContainsKey('WindowArrangementActive') $false; continue }
    Assert-Equal $fakeHive.values.ContainsKey($cases[$item.Id][0]) $false
}
foreach ($name in $names) { Assert-Equal $fakeHive.values.ContainsKey($name) $false }
Assert-Equal $fakeHive.paths.Count 13
"PASS: 20 preferences, 32 color transitions, classic recovery conflicts, battery eligibility and disconnect, Storage Sense schedule, folder template protection, navigation pins, Sticky Keys, Snap, mixed suggestions, partial write rollback, search modes, policies, EN/AR, stale previews, conflicts and standalone recovery after portable move."

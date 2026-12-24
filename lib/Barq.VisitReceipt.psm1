#requires -Version 5.1
Set-StrictMode -Version 2
Import-Module (Join-Path $PSScriptRoot 'Barq.WinGetRuns.psm1')

$verifiedStatuses = 'GameModeApplied','GameModeRestored','RecordingDisabled','RecordingRestored',
    'XboxStartupDisabled','XboxStartupRestored','GraphicsApplied','GraphicsRestored','PowerPlanApplied','PowerPlanRestored',
    'TweakStored','TweakRestored','SysMainStopped','SysMainRestored','EthernetValueStored','EthernetOriginalStored'
$verifiedStatuses += 'ExplorerApplied','ExplorerRestored','ReceiptDnsApplied','ReceiptDnsRestored','TweakAppRemoved'
$attemptStatuses = $verifiedStatuses + @('ReceiptHandoff','TweakAppRestartRequired','TweakAppOpened','TweakAppWindowsOpened','TweakAppUnverified','TweakAppEdgeRetained','TweakCancelled','TweakDenied','TweakAlreadySet','TweakExternalChange','TweakUnknownState',
    'TweakNoRecovery','TweakUnsupportedWindows','TweakSettingsOpened','EthernetHandoffSaved','EthernetLocalRequired',
    'EthernetRestoreFirst','DisplayTimeoutRestricted','PowerPlanRestricted','PowerPlanRestoreFirst','PowerPlanTargetUnavailable',
    'PowerPlanChanged','GameModeChanged','GameModeRestoreFirst','RecordingChanged','XboxStartupChanged','GraphicsChanged')

function Test-BarqVisitVerifiedTweak([string]$Status) {
    $Status -cin $verifiedStatuses
}

function Get-ReceiptText($Resources,[string]$Key) {
    $property = $Resources.PSObject.Properties[$Key]
    if (!$property -or $property.Value -isnot [string]) { throw "Missing visit receipt text: $Key" }
    $property.Value
}

function Add-ReceiptRow($Html,[string[]]$Values,[string[]]$Labels,[switch]$Recovery,[switch]$App,[switch]$Incomplete) {
    if ($Incomplete) { $null = $Html.Append('<tr class="incomplete">') }
    else { $null = $Html.Append('<tr>') }
    $i = 0
    foreach ($value in $Values) {
        $null = $Html.Append('<td data-label="').Append($Labels[$i]).Append('"')
        if ($App -and !$i) { $null = $Html.Append(' dir="ltr"') }
        $null = $Html.Append('>')
        $i++
        if ($Recovery -and $value.StartsWith('%LOCALAPPDATA%\Barq\',[StringComparison]::Ordinal)) {
            $lines = $value -split ' \| ',2
            $null = $Html.Append('<div dir="ltr"><code>').Append([Net.WebUtility]::HtmlEncode($lines[0])).Append('</code>')
            if ($lines.Count -gt 1) {
                $null = $Html.Append('<br><code>').Append([Net.WebUtility]::HtmlEncode($lines[1])).Append('</code>')
            }
            $null = $Html.Append('</div>')
        } else { $null = $Html.Append([Net.WebUtility]::HtmlEncode($value)) }
        $null = $Html.Append('</td>')
    }
    $null = $Html.AppendLine('</tr>')
}

function Get-ReceiptRecovery([string]$Id) {
    $folder = switch ($Id) {
        'GameMode' { 'GameModeRecovery' }
        'BackgroundRecording' { 'BackgroundRecordingRecovery' }
        'XboxStartup' { 'XboxStartupRecovery' }
        'FortniteGraphics' { 'FortniteGraphicsRecovery' }
        'PowerPlans' { 'PowerPlanRecovery' }
    }
    if ($folder) {
        $scriptName = if ($Id -ceq 'PowerPlans') { 'PowerPlan' } else { $Id }
        return '%LOCALAPPDATA%\Barq\{0} | .\{1}.ps1 -Action Restore' -f $folder,$scriptName
    }
    if ($Id -cin 'PcieAc','PcieDc','DisplayTimeoutAc','DisplayTimeoutDc','PointerPrecision','SysMain','Mpo') {
        return '%LOCALAPPDATA%\Barq\GamingRecovery\{0} | .\GamingSetting.ps1 -Id {0} -Action Restore' -f $Id
    }
    if ($Id -cin 'EthernetEee','EthernetGreen','EthernetUltraLow','EthernetInterrupt') {
        return '%LOCALAPPDATA%\Barq\EthernetRecovery\{0}\<adapter GUID> | .\EthernetSettings.ps1 -Action Restore -Id {0} -AdapterGuid <adapter GUID> -AtPhysicalConsole' -f $Id
    }
}

function Add-ReceiptFrames($Html,$Visit,$Resources) {
    function Read-Number($Object,$Key) {
        if (!$Object -or !$Object.PSObject.Properties[$Key]) { return $null }
        $v = $Object.$Key
        if ($v -is [int] -or $v -is [long] -or $v -is [decimal] -or ($v -is [double] -and ![double]::IsInfinity($v) -and ![double]::IsNaN($v))) {
            return $v.ToString([CultureInfo]::InvariantCulture)
        }
    }
    $before = $Visit.before.frames
    $after = if ($Visit.PSObject.Properties['after'] -and $Visit.after) { $Visit.after.frames }
    $paired = $after -and $after.status -ceq 'Observed' -and $before.status -ceq 'Observed' -and
        $Visit.comparison.status -ceq 'ObservedDifference' -and $Visit.comparison.PSObject.Properties['frameDeltas'] -and $Visit.comparison.frameDeltas
    $note = if ($paired) { 'TestTimingHelp' } else { 'ReportNoDelta' }
    $null = $Html.Append('<h2>').Append([Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources 'Frames'))).Append('</h2><p>').Append([Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $note))).Append('</p>')
    $null = $Html.Append('<table><thead><tr>')
    $labels = @(foreach ($key in 'TestMetric','TestBefore','TestAfter','TestDelta') {
        $label = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $key))
        $null = $Html.Append('<th scope="col">').Append($label).Append('</th>')
        $label
    })
    $null = $Html.Append('</tr></thead><tbody>')
    foreach ($key in 'p50Ms','p95Ms','p99Ms','maxMs','spikeCount') {
        $metric = if ($key -eq 'spikeCount') { Get-ReceiptText $Resources 'Spikes' } else { $key.Replace('Ms','').ToUpperInvariant() + ' (ms)' }
        $a = if ($before.status -ceq 'Observed') { Read-Number $before $key }
        $b = if ($after -and $after.status -ceq 'Observed') { Read-Number $after $key }
        $d = if ($paired -and $a -and $b) { Read-Number $Visit.comparison.frameDeltas $key }
        $values = @(foreach ($v in $metric,$a,$b,$d) { if ($null -eq $v) { [string][char]0x2014 } else { $v } })
        Add-ReceiptRow $Html $values $labels
    }
    $null = $Html.Append('</tbody></table>')
}

function New-BarqVisitReceiptHtml {
    [CmdletBinding()]
    param(
        [ValidateSet('en','ar')][string]$Language,
        $Resources,
        [object[]]$PackageCatalog,
        [object[]]$TweakCatalog,
        [object[]]$WinGetAttempts,
        [hashtable]$TweakResults,
        [hashtable]$VerifiedTweaks,
        [string[]]$SelectedTweaks,
        [object[]]$FollowUp,
        [string]$DesktopStyle,
        [ValidateLength(0,80)][string]$Contact,
        $Measurements,
        [object[]]$ActivitySections
    )
    $results = [ordered]@{}
    $restartApps = @{}
    $reload = [Collections.Generic.List[string]]::new()
    foreach ($attempt in $WinGetAttempts) {
        $action = switch -CaseSensitive ($attempt.action) {
            'InstallBatch' { 'Install' }
            { $_ -cin 'Install','Uninstall','Check' } { $_ }
        }
        if (!$action) { continue }
        $run = try { Read-BarqWinGetRun $attempt.path $PackageCatalog.id } catch { $null }
        if ($run -and ($run.action -cne $attempt.action -or
            (Compare-Object @($run.targets | Sort-Object) @($attempt.targets | Sort-Object) -CaseSensitive))) { $run = $null }
        foreach ($id in $attempt.targets) {
            $package = $PackageCatalog | Where-Object id -CEQ $id | Select-Object -First 1
            if (!$package) { continue }
            $row = if ($run) { $run.rows | Where-Object id -CEQ $id | Select-Object -First 1 }
            $outcome = if (!$row -or $row.outcome -cin 'Pending','Working') {'Incomplete'} else {$row.outcome}
            if ($outcome -cin 'Verified','AlreadySatisfied') {
                $expected = if ($action -ceq 'Install') {'Installed'} elseif ($action -ceq 'Uninstall') {'Absent'}
                if (!$expected -or $row.installed -cne $expected) { $outcome = 'Unknown' }
            }
            if ($outcome -ceq 'RestartRequired') { $restartApps["$action/$id"] = $package.name }
            else { $restartApps.Remove("$action/$id") }
            $results["$action/$id"] = @($package.name,(Get-ReceiptText $Resources "WingetRunAction$action"),
                (Get-ReceiptText $Resources "WingetOutcome$outcome"))
        }
    }
    $tweaks = @(foreach ($entry in $TweakCatalog) {
        $last = $TweakResults[$entry.Id]
        $verified = $VerifiedTweaks[$entry.Id]
        if (!$last -and !$verified -and $entry.Id -cnotin $SelectedTweaks) { continue }
        $lastKey = if (!$last) {'VisitReceiptSkipped'} elseif ($last -ceq 'GameModeApplied') {'VisitReceiptGameModeOn'}
            elseif ($last -cin $attemptStatuses) {$last} else {'VisitReceiptUnverified'}
        $verifiedKey = if ($verified -ceq 'GameModeApplied') {'VisitReceiptGameModeOn'}
            elseif (Test-BarqVisitVerifiedTweak $verified) {$verified} else {'VisitReceiptNone'}
        $restartKey = if ($last -ceq 'TweakAppRestartRequired') { 'TweakRestartWindows' }
        elseif ($verifiedKey -cne 'VisitReceiptNone' -and ($entry -is [hashtable] -or $entry.PSObject.Properties['Restart']) -and
            $entry.Restart -cin 'TweakRestartGame','TweakRestartWindows','TweakRestartAdapter','TweakShellReload','TweakShellSignIn') {
            $entry.Restart
        } else { 'VisitReceiptNone' }
        if ($restartKey -ne 'VisitReceiptNone') { $reload.Add((Get-ReceiptText $Resources $entry.Label)) }
        $latestText = if ($lastKey -ceq $verifiedKey) { Get-ReceiptText $Resources 'VisitReceiptConfirmed' }
            else { Get-ReceiptText $Resources $lastKey }
        $restartText = if ($restartKey -eq 'VisitReceiptNone') { [string][char]0x2014 }
            else { Get-ReceiptText $Resources $restartKey }
        ,@((Get-ReceiptText $Resources $entry.Label),(Get-ReceiptText $Resources $verifiedKey),$latestText,$restartText)
    })
    $recovery = @(foreach ($entry in $TweakCatalog) {
        if ($entry.Id -cnotin @($FollowUp | ForEach-Object target)) { continue }
        $instructions = if ($entry.Id -ceq 'Hags') { Get-ReceiptText $Resources 'VisitReceiptHagsRecovery' }
            elseif ($entry.PSObject.Properties['Engine'] -and $entry.Engine -ceq 'ShellPreference' -and $entry.Id -cmatch '^[A-Za-z][A-Za-z0-9]{0,31}$') {
                '%LOCALAPPDATA%\Barq\ShellRecovery\{0} | .\DesktopShellPreference.ps1 -Id {0} -Action Restore' -f $entry.Id
            }
            else { Get-ReceiptRecovery $entry.Id }
        if ($instructions) { ,@((Get-ReceiptText $Resources $entry.Label),$instructions) }
    })

    $html = [Text.StringBuilder]::new()
    $direction = if ($Language -ceq 'ar') {'rtl'} else {'ltr'}
    $title = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources 'VisitReceiptTitle'))
    $intro = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources 'VisitReceiptIntro'))
    $null = $html.AppendLine("<!doctype html><html lang=""$Language"" dir=""$direction""><head><meta charset=""utf-8"">")
    $null = $html.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $null = $html.AppendLine('<meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''">')
    $null = $html.AppendLine("<title>$title</title>")
    if ($DesktopStyle) {
        $null = $html.AppendLine("<style>body{margin:0;background:#111214;font:15px/1.6 'Segoe UI',Tahoma,sans-serif}$DesktopStyle</style></head>")
    } else {
    $null = $html.AppendLine(@'
<style>
*{box-sizing:border-box}body{margin:0;background:#edf1f3;color:#162431;font:15px/1.6 "Segoe UI",Tahoma,sans-serif}
main{max-width:980px;margin:24px auto;background:white;padding:0 36px 36px}
header{margin:0 -36px 24px;padding:24px 36px;background:#122331;color:white;border-top:4px solid #28c3b0}
header div{display:flex;align-items:center;justify-content:space-between;gap:12px}
strong{font-size:22px;letter-spacing:-.5px}strong span{color:#49dbc3;font-size:28px}
h1,h2,p{margin:0}h1{font-size:26px}header p{color:#d5e2eb;margin-top:6px}
aside{padding:10px 14px;background:#fff7e5;border-inline-start:4px solid #bf750e;color:#704007}
aside b{margin-inline-end:14px}h2{font-size:19px;margin:24px 0 10px;color:#114b4c}
h2 small{margin-inline-start:10px;font-size:15px;color:#557275;font-weight:500}
p{color:#485c6b;margin-bottom:10px}header p{margin-bottom:0}
table{border-collapse:collapse;width:100%;font-size:14px}
td,th{padding:10px 12px;border-bottom:1px solid #dae3e8;text-align:start;vertical-align:top;overflow-wrap:anywhere}
th{background:#eaf1f3;color:#344f5f}td:first-child{font-weight:600;width:23%}
html[dir=rtl] td[dir=ltr]{text-align:right}.incomplete td:last-child{font-weight:600;color:#9b4b06;background:#fff7e5}
td div{padding:6px 10px;background:#f4f7f8;text-align:left}code{font:13px/1.55 Consolas,monospace}
@media screen and (max-width:700px){
main{margin:0;padding:0 14px 20px}header{margin:0 -14px 16px;padding:16px 14px}h1{font-size:20px}strong{font-size:17px}
table,tbody,tr,td{display:block}thead{position:absolute;clip-path:inset(50%);width:1px;height:1px;overflow:hidden}
tr{border-bottom:1px solid #c6d3d8;padding-bottom:8px}td:first-child{background:#eaf1f3;width:100%}
td{border:0;padding:6px 9px}td:not(:first-child):before{content:attr(data-label);display:block;font-size:12px;color:#426067;font-weight:600}
}
@media print{@page{size:A4;margin:12mm}body,main,header{margin:0;padding:0;background:white;color:black}
header{padding:8px 0}header p,strong span{color:#162431}h2,header,p,aside{break-after:avoid}tr{break-inside:avoid}
td,th{padding:6px 8px}table,body{font-size:10pt}code{font-size:9pt}}
</style></head>
'@)
    }
    if ($DesktopStyle) {
        $date = [DateTimeOffset]::Now.ToString('yyyy-MM-dd HH:mm zzz',[CultureInfo]::InvariantCulture)
        $null = $html.AppendLine("<body><main class=""visit-paper""><header><div><strong dir=""ltr"">Barq</strong><time dir=""ltr"">$date</time></div><h1>$title</h1><p>$intro</p>")
        if ($Contact) { $null = $html.Append('<p><bdi>').Append([Net.WebUtility]::HtmlEncode($Contact)).Append('</bdi></p>') }
        $null = $html.AppendLine('</header>')
        $null = $html.Append('<section>')
        foreach ($pair in @(@('VisitReceiptApps',$results.Count),@('TweaksTab',$tweaks.Count),@('VisitReceiptRecovery',$recovery.Count))) {
            $label = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $pair[0]))
            $null = $html.Append("<div>$label<b>$($pair[1])</b></div>")
        }
        $null = $html.Append('</section>')
    } else {
        $null = $html.AppendLine("<body><main><header><div><h1>$title</h1><strong dir=""ltr""><span>&#991;</span> Barq</strong></div><p>$intro</p></header>")
    }
    if ($reload.Count -or $restartApps.Count) {
        $caption = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources 'VisitReceiptReload'))
        $names = @(@($restartApps.Values) + $reload.ToArray() | Select-Object -Unique | ForEach-Object {
            '<bdi>' + [Net.WebUtility]::HtmlEncode($_) + '</bdi>'
        })
        $null = $html.AppendLine("<aside><b>$caption</b>" + ($names -join ' &middot; ') + '</aside>')
    }
    $sections = @(
        @{name='VisitReceiptApps'; columns=@('VisitReceiptItem','VisitReceiptAction','VisitReceiptResult'); rows=@($results.Values)}
        @{name='TweaksTab'; columns=@('VisitReceiptItem','VisitReceiptVerified','VisitReceiptLatest','VisitReceiptRestart'); rows=$tweaks}
        if ($DesktopStyle) { $ActivitySections }
        @{name='VisitReceiptRecovery'; columns=@('VisitReceiptItem','VisitReceiptInstructions'); rows=$recovery}
    )
    foreach ($section in $sections) {
        $heading = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $section.name))
        $null = $html.AppendLine("<h2>$heading<small>$($section.rows.Count)</small></h2>")
        if ($section.name -ceq 'VisitReceiptRecovery' -and $section.rows.Count) {
            $note = if (@($FollowUp | Where-Object { $_.target -like 'Ethernet*' }).Count) { 'VisitReceiptRecoveryNote' } else { 'VisitReceiptLocalRecovery' }
            $text = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $note))
            $null = $html.AppendLine("<p>$text</p>")
        }
        if (!$section.rows.Count) {
            $empty = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources 'VisitReceiptNone'))
            $null = $html.AppendLine("<p>$empty</p>")
            continue
        }
        $null = $html.Append('<table><thead><tr>')
        $labels = @()
        foreach ($column in $section.columns) {
            $text = [Net.WebUtility]::HtmlEncode((Get-ReceiptText $Resources $column))
            $labels += $text
            $null = $html.Append('<th scope="col">').Append($text).Append('</th>')
        }
        $null = $html.AppendLine('</tr></thead><tbody>')
        foreach ($row in $section.rows) {
            $app = $section.name -ceq 'VisitReceiptApps'
            $incomplete = $app -and $row[2] -ceq $Resources.WingetOutcomeIncomplete
            Add-ReceiptRow $html $row $labels -Recovery:($section.name -ceq 'VisitReceiptRecovery') -App:$app -Incomplete:$incomplete
        }
        $null = $html.AppendLine('</tbody></table>')
    }
    if ($DesktopStyle -and $Measurements) {
        Add-ReceiptFrames $html $Measurements $Resources
    }
    $null = $html.AppendLine('</main></body></html>')
    $html.ToString()
}

Export-ModuleMember -Function New-BarqVisitReceiptHtml,Test-BarqVisitVerifiedTweak

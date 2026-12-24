#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$package = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $package 'lib\Barq.WinGetRuns.psm1')
Import-Module (Join-Path $package 'lib\Barq.VisitReceipt.psm1')
$root = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('VisitReceipt-' + [guid]::NewGuid().ToString('N')))).FullName
$catalog = @(
    @{id='Barq.SampleOne'; name='First <sample>'},
    @{id='Barq.SampleTwo'; name='Second sample'},
    @{id='Barq.SampleThree'; name='Third sample'},
    @{id='Barq.RestartApp'; name='Restart sample'}
)
$ids = @($catalog | ForEach-Object { $_.id })
$firstPath = New-BarqWinGetRun $root InstallBatch $ids[0..2] $null
$first = Read-BarqWinGetRun $firstPath $ids
$first.rows[0].outcome = 'Verified'
$first.rows[0].installed = 'Installed'
$first.rows[1].outcome = 'Failed'
$first.rows[2].outcome = 'Working'
$first | Add-Member -NotePropertyName localDetails -NotePropertyValue 'C:\Users\PrivateName\secret-identifier'
Save-BarqWinGetRun $firstPath $first

$retryPath = New-BarqWinGetRun $root InstallBatch @($ids[1]) $first
$retry = Read-BarqWinGetRun $retryPath $ids
$retry.rows[0].outcome = 'Unknown'
$retry.rows[1].outcome = 'Verified'
$retry.rows[1].installed = 'Installed'
Save-BarqWinGetRun $retryPath $retry

$uninstallPath = New-BarqWinGetRun $root Uninstall @($ids[0]) $null
$uninstall = Read-BarqWinGetRun $uninstallPath $ids
$uninstall.rows[0].outcome = 'Verified'
$uninstall.rows[0].installed = 'Absent'
Save-BarqWinGetRun $uninstallPath $uninstall
$restartPath = New-BarqWinGetRun $root Install @($ids[3]) $null
$restart = Read-BarqWinGetRun $restartPath $ids
$restart.rows[0].outcome = 'RestartRequired'
Save-BarqWinGetRun $restartPath $restart

$params = @{
    PackageCatalog=$catalog
    TweakCatalog=(Import-PowerShellDataFile -LiteralPath (Join-Path $package 'lib\Barq.Tweaks.psd1')).Entries
    WinGetAttempts=@(
        @{path=$firstPath;action='InstallBatch';targets=$ids[0..2]}
        @{path=$retryPath;action='InstallBatch';targets=@($ids[1])}
        @{path=$uninstallPath;action='Uninstall';targets=@($ids[0])}
        @{path=$restartPath;action='Install';targets=@($ids[3])}
    )
    TweakResults=@{FortniteGraphics='TweakCancelled'; Mpo='injected-private-status'}
    VerifiedTweaks=@{FortniteGraphics='GraphicsApplied'}
    SelectedTweaks=@('DisplayTimeoutAc')
    FollowUp=@(@{target='FortniteGraphics'; path='C:\Users\PrivateName'},@{target='EthernetEee'; adapter='secret-identifier'})
}
$encode = { param([string]$Text) [Net.WebUtility]::HtmlEncode($Text) }
foreach ($language in 'en','ar') {
    $strings = [IO.File]::ReadAllText((Join-Path $package "ui\$language.json")) | ConvertFrom-Json
    $html = New-BarqVisitReceiptHtml @params -Language $language -Resources $strings
    $direction = if ($language -ceq 'ar') {'rtl'} else {'ltr'}
    if (!$html.Contains("lang=""$language"" dir=""$direction""") -or $html -match 'PrivateName|secret-identifier|injected-private-status' -or
        !$html.Contains('First &lt;sample&gt;') -or $html.Contains('First <sample>') -or
        !$html.Contains('%LOCALAPPDATA%\Barq\FortniteGraphicsRecovery') -or !$html.Contains('&lt;adapter GUID&gt;')) {
        throw "Wrong direction, recovery hint or privacy output in $language."
    }
    $expect = @(
        '<td>{0}</td><td>{1}</td><td>{2}</td>' -f (& $encode 'First <sample>'),(& $encode $strings.WingetRunActionInstall),(& $encode $strings.WingetOutcomeVerified)
        '<td>{0}</td><td>{1}</td><td>{2}</td>' -f (& $encode 'Second sample'),(& $encode $strings.WingetRunActionInstall),(& $encode $strings.WingetOutcomeVerified)
        '<td>{0}</td><td>{1}</td><td>{2}</td>' -f (& $encode 'Third sample'),(& $encode $strings.WingetRunActionInstall),(& $encode $strings.WingetOutcomeIncomplete)
        '<td>{0}</td><td>{1}</td><td>{2}</td>' -f (& $encode 'First <sample>'),(& $encode $strings.WingetRunActionUninstall),(& $encode $strings.WingetOutcomeVerified)
        '<td>{0}</td><td>{1}</td><td>{2}</td>' -f (& $encode 'Restart sample'),(& $encode $strings.WingetRunActionInstall),(& $encode $strings.WingetOutcomeRestartRequired)
        '<td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td>' -f (& $encode $strings.FortniteGraphics),(& $encode $strings.GraphicsApplied),(& $encode $strings.TweakCancelled),(& $encode $strings.TweakRestartGame)
        (& $encode $strings.VisitReceiptSkipped)
        (& $encode $strings.VisitReceiptUnverified)
    )
    if (!$html.Contains('data-label="' + (& $encode $strings.VisitReceiptLatest) + '"') -or
        !$html.Contains('<bdi>Restart sample</bdi>')) { throw 'Missing mobile label or restart summary' }
    $cells = $html -replace '<td data-label="[^"]*"( dir="ltr")?>','<td>'
    foreach ($region in $expect) { if (!$cells.Contains($region)) { throw "Missing visit result in ${language}: $region" } }
}
[pscustomobject]@{fixture='Verified'; languages=2; appOperations=5; privateFieldsExcluded=$true}

#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('en','ar')][string]$Language,
    [Parameter(Mandatory)][string]$DataRoot,
    [object]$Owner,
    [switch]$Smoke,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$NormalTempCase,
    [object]$NormalTempPreview
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$repo = Split-Path $PSScriptRoot -Parent
$control = Join-Path $repo 'SmartCleanup.ps1'
Import-Module (Join-Path $repo 'lib\Barq.Common.psm1')
Import-Module (Join-Path $repo 'lib\Barq.Report.psm1')
. (Join-Path $PSScriptRoot 'CleanupGuestGuard.ps1')
$strings = Read-BarqJsonInput (Join-Path $PSScriptRoot "CleanupLab.$Language.json")
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$reader = [Xml.XmlReader]::Create((Join-Path $PSScriptRoot 'CleanupLab.xaml'))
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
if ($Owner) { $window.Owner = $Owner }
else { $window.WindowStartupLocation = 'CenterScreen' }
$window.Title = $strings.Heading
$window.FlowDirection = if ($Language -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
$ui = @{}
foreach ($name in 'Heading','Scope','StatusText','Preview','Apply','Rows') { $ui[$name] = $window.FindName($name) }
$ui.Heading.Text = $strings.Heading
$ui.Scope.Text = $strings.Scope
$ui.Preview.Content = $strings.Preview
$ui.Apply.Content = $strings.Apply
$session = @{ caseId=''; root=''; preview=$null; result=$null }

function Update-CleanupSelection {
    $ui.Apply.IsEnabled = ($null -ne $session.preview -and
        @($ui.Rows.Children | Where-Object IsChecked -EQ $true).Count -gt 0)
}

function Show-CleanupError($Failure) {
    $session.preview = $null
    $ui.Rows.Children.Clear()
    $ui.Apply.IsEnabled = $false
    $ui.StatusText.Text = if ($Failure.Exception.Message -eq 'CleanupPreviewChanged') {$strings.PreviewChanged} else {$strings.Error}
    Write-BarqError $DataRoot 'CleanupLab' $Failure.Exception
}

function Show-CleanupPreview($Preview) {
    if ($Preview.candidates.Count -eq 0 -or !$Preview.previewHash) { throw 'Fixture preview is incomplete.' }
    foreach ($candidate in ($Preview.candidates | Sort-Object path)) {
        $row = [Windows.Controls.CheckBox]::new()
        $row.Tag = $candidate.number
        $row.Content = '{0} ({1} B)' -f [IO.Path]::GetFileName($candidate.path),$candidate.bytes
        $row.Margin = '4,7,4,7'
        $row.Add_Checked({ Update-CleanupSelection })
        $row.Add_Unchecked({ Update-CleanupSelection })
        $null = $ui.Rows.Children.Add($row)
    }
    $session.preview = $Preview
    $ui.StatusText.Text = $strings.Review
}

try {
    $null = Get-BarqCleanupGuestRoot
    $ui.Preview.IsEnabled = $true
    $ui.StatusText.Text = $strings.Ready
} catch { $ui.StatusText.Text = $strings.Unsupported }
if ($NormalTempCase) {
    $ui.Preview.Visibility = 'Collapsed'
    if ($ui.Preview.IsEnabled) {
        $session.caseId = $NormalTempCase
        $session.root = Get-BarqCleanupFixtureRoot (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp') $NormalTempCase
        Show-CleanupPreview $NormalTempPreview
    }
}

$ui.Preview.Add_Click({
    $session.preview = $null
    $session.result = $null
    $ui.Rows.Children.Clear()
    $ui.Apply.IsEnabled = $false
    try {
        $session.caseId = [guid]::NewGuid().ToString('N')
        $session.root = Join-Path (Join-Path (Get-BarqCleanupGuestRoot) $session.caseId) 'Temp'
        Assert-BarqCleanupLabDirectory $session.root
        $null = [IO.Directory]::CreateDirectory($session.root)
        $old = [datetime]::UtcNow.AddDays(-45)
        foreach ($name in Get-BarqCleanupFixtureNames) {
            $path = Join-Path $session.root $name
            $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            try { $file.WriteByte(42) } finally { $file.Dispose() }
            [IO.File]::SetCreationTimeUtc($path,$old)
            [IO.File]::SetLastWriteTimeUtc($path,$old)
        }
        $preview = & $control -HyperVGuest -LabCase $session.caseId
        if ($preview.count -ne @(Get-BarqCleanupFixtureNames).Count) { throw 'Fixture preview is incomplete.' }
        Show-CleanupPreview $preview
    } catch { Show-CleanupError $_ }
})

$ui.Apply.Add_Click({
    if (!$session.preview) { return }
    $selection = @($ui.Rows.Children | Where-Object IsChecked -EQ $true | ForEach-Object Tag)
    if (!$selection.Count) { return }
    $preview = $session.preview
    $session.preview = $null
    $ui.Apply.IsEnabled = $false
    try {
        $result = & $control -Apply -HyperVGuest -NormalTempLab:([bool]$NormalTempCase) -LabCase $session.caseId -PlanId $preview.planId `
            -PreviewHash $preview.previewHash -Select $selection -Confirm:$false
        $session.result = $result
        $ui.Rows.Children.Clear()
        foreach ($candidate in ($preview.candidates | Sort-Object path)) {
            $item = $result.items | Where-Object number -EQ $candidate.number
            $reason = $strings.Unselected
            if ($item) {
                $property = $strings.PSObject.Properties[$item.status]
                $reason = if ($property) {$property.Value} else {$strings.OtherStatus -f $item.status}
            }
            $row = [Windows.Controls.TextBlock]::new()
            $row.Text = '{0} - {1}' -f [IO.Path]::GetFileName($candidate.path),$reason
            $row.TextWrapping = 'Wrap'
            $row.Margin = '4,7,4,7'
            $null = $ui.Rows.Children.Add($row)
        }
        $ui.StatusText.Text = $strings.Result -f $result.removed,$result.removedLogicalBytes
    } catch { Show-CleanupError $_ }
})

if ($Smoke) {
    $window.Show()
    try {
        $expectedFlow = if ($Language -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
        if ($window.FlowDirection -ne $expectedFlow -or $ui.Apply.IsEnabled) { throw 'Initial UI check failed.' }
        if (!$ui.Preview.IsEnabled) {
            if ($ui.StatusText.Text -cne $strings.Unsupported) { throw 'Guest guard message check failed.' }
            return [pscustomobject]@{ status='HostBlocked'; language=$Language }
        }
        . (Join-Path $PSScriptRoot 'Verify-CleanupLabUi.ps1') -ApprovedPreview:([bool]$NormalTempCase)
    } finally { $window.Close() }
    return
}
$null = $window.ShowDialog()

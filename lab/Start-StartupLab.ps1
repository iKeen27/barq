#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('en','ar')][string]$Language,
    [Parameter(Mandatory)][string]$DataRoot,
    [object]$Owner,
    [switch]$Smoke,
    [switch]$SmokeCycle
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$lib = Join-Path (Split-Path $PSScriptRoot -Parent) 'lib'
Import-Module (Join-Path $lib 'Barq.Common.psm1')
Import-Module (Join-Path $lib 'Barq.Report.psm1')
. (Join-Path $PSScriptRoot 'StartupAppGuestGuard.ps1')

$control = Join-Path $PSScriptRoot 'EverythingStartupControl.ps1'
$strings = Read-BarqJsonInput (Join-Path $PSScriptRoot "StartupLab.$Language.json")
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$reader = [Xml.XmlReader]::Create((Join-Path $PSScriptRoot 'StartupLab.xaml'))
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
if ($Owner) { $window.Owner = $Owner }
else { $window.WindowStartupLocation = 'CenterScreen' }
$window.Title = $strings.Heading
$window.FlowDirection = if ($Language -eq 'ar') {'RightToLeft'} else {'LeftToRight'}
$ui = @{}
foreach ($name in 'Heading','ScopeNote','Actions','LabStatus','Preview','Apply','RecoveryLabel','Recovery','Restore','RecoveryHint','RecoveryCommand') {
    $ui[$name] = $window.FindName($name)
}
foreach ($name in 'Heading','ScopeNote','RecoveryLabel','RecoveryHint') { $ui[$name].Text = $strings.$name }
foreach ($name in 'Preview','Apply','Restore') { $ui[$name].Content = $strings.$name }
[Windows.Automation.AutomationProperties]::SetName($ui.Recovery, $strings.RecoveryLabel)
[Windows.Automation.AutomationProperties]::SetName($ui.RecoveryCommand, $strings.RecoveryCommand)
$script:previewId = ''
$script:recoveryRoot = ''

function Get-LabAvailability {
    try { $guest = Get-BarqStartupAppGuest -HyperVGuest }
    catch { return @{status='Unsupported'} }
    $version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($version.EditionID -cne 'Professional' -or $version.CurrentBuild -ne '26300') {
        return @{status='Unsupported'}
    }
    if (@(Get-NetAdapter | Where-Object Status -eq 'Up').Count) { return @{status='NetworkConnected'} }
    return @{status='Ready'; recovery=(Join-Path $guest.root 'Recovery')}
}

function Update-LabRecoveryList([string]$SelectedId) {
    $ui.Recovery.Items.Clear()
    if (![IO.Directory]::Exists($script:recoveryRoot)) { return }
    $folders = Get-ChildItem -LiteralPath $script:recoveryRoot -Directory | Sort-Object CreationTimeUtc -Descending
    foreach ($folder in $folders) {
        if ($folder.Name -cnotmatch '^[a-f0-9]{32}$' -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        if (![IO.File]::Exists((Join-Path $folder.FullName 'Original.bin'))) { continue }
        $item = [Windows.Controls.ComboBoxItem]::new()
        $item.Tag = $folder.Name
        $item.Content = $folder.CreationTime.ToString('yyyy-MM-dd HH:mm:ss') + '   ' + $folder.Name.Substring(0,8)
        $null = $ui.Recovery.Items.Add($item)
        if ($folder.Name -ceq $SelectedId) { $ui.Recovery.SelectedItem = $item }
    }
}

function Get-LabRecoveryScript([string]$Id) {
    if ($Id -cnotmatch '^[a-f0-9]{32}$') { throw 'Invalid recovery ID.' }
    $folder = Join-Path $script:recoveryRoot $Id
    foreach ($file in 'EverythingStartupControl.ps1','StartupAppGuestGuard.ps1') {
        $original = Join-Path $PSScriptRoot $file
        $durable = Join-Path $folder $file
        if ((Get-FileHash -LiteralPath $original).Hash -cne (Get-FileHash -LiteralPath $durable).Hash) {
            throw 'Independent recovery files do not match the lab.'
        }
    }
    return (Join-Path $folder 'EverythingStartupControl.ps1')
}

function Invoke-LabAction([string]$Action) {
    $actionStatus = 'Error'
    $id = $script:previewId
    $script:previewId = ''
    $ui.Apply.IsEnabled = $false
    try {
        $availability = Get-LabAvailability
        if ($availability.status -ne 'Ready') {
            $ui.Actions.IsEnabled = $false
            $actionStatus = $availability.status
        } else {
            $script:recoveryRoot = $availability.recovery
            switch ($Action) {
                'Inspect' { $result = & $control -Action Inspect -HyperVGuest }
                'Preview' {
                    $result = & $control -Action Preview -HyperVGuest
                    if ($result.status -eq 'PreviewSaved') {
                        $script:previewId = $result.id
                        $ui.Apply.IsEnabled = $true
                    }
                }
                'Apply' {
                    $result = & $control -Action Apply -Id $id -HyperVGuest -Confirm:$false
                    Update-LabRecoveryList $id
                }
                'Restore' {
                    $id = $ui.Recovery.SelectedItem.Tag
                    $durable = Get-LabRecoveryScript $id
                    $result = & $durable -Action Restore -Id $id -HyperVGuest -Confirm:$false
                }
            }
            $actionStatus = $result.status
            if ($Action -eq 'Inspect') {
                Update-LabRecoveryList ''
                $ui.Actions.IsEnabled = $true
            }
        }
    } catch {
        Write-BarqError $DataRoot "StartupLab$Action" $_.Exception
        if ($Action -eq 'Apply') { Update-LabRecoveryList $id }
    }
    $ui.LabStatus.Tag = $actionStatus
    $ui.LabStatus.Text = $strings.$actionStatus
}

$ui.Recovery.Add_SelectionChanged({
    $ui.Restore.IsEnabled = $false
    $ui.RecoveryHint.Visibility = 'Collapsed'
    $ui.RecoveryCommand.Visibility = 'Collapsed'
    if (!$ui.Recovery.SelectedItem) { return }
    try {
        $id = $ui.Recovery.SelectedItem.Tag
        $durable = Get-LabRecoveryScript $id
        $quotedPath = $durable.Replace("'", "''")
        $ui.RecoveryCommand.Text = ('powershell.exe -NoP -NoExit -EP Bypass -C "& ''{0}'' -Action Restore -Id {1} -HyperVGuest -Confirm:$false"' -f $quotedPath,$id)
        $ui.RecoveryHint.Visibility = 'Visible'
        $ui.RecoveryCommand.Visibility = 'Visible'
        $ui.Restore.IsEnabled = $true
    } catch {
        Write-BarqError $DataRoot 'StartupLabRecoveryRecord' $_.Exception
        $ui.LabStatus.Tag = 'Error'
        $ui.LabStatus.Text = $strings.Error
    }
})
$ui.Preview.Add_Click({ Invoke-LabAction 'Preview' })
$ui.Apply.Add_Click({ if ($script:previewId) { Invoke-LabAction 'Apply' } })
$ui.Restore.Add_Click({ if ($ui.Recovery.SelectedItem) { Invoke-LabAction 'Restore' } })
Invoke-LabAction 'Inspect'

if ($Smoke -or $SmokeCycle) {
    $window.Show()
    try {
        $window.UpdateLayout()
        if ($SmokeCycle) {
            if ($ui.LabStatus.Tag -cne 'EligibleForLab' -or !$ui.Preview.IsEnabled -or $ui.Apply.IsEnabled) {
                throw 'The startup test target is not ready.'
            }
            $ui.Preview.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($ui.LabStatus.Tag -cne 'PreviewSaved' -or !$ui.Apply.IsEnabled -or !$script:previewId) {
                throw 'Startup preview did not enable apply.'
            }
            $trialId = $script:previewId
            try {
                $ui.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                if ($ui.LabStatus.Tag -cne 'DisableVerified' -or !$ui.Restore.IsEnabled -or
                    $ui.Recovery.SelectedItem.Tag -cne $trialId) { throw 'Startup disable was not verified.' }
                $ui.Restore.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                if ($ui.LabStatus.Tag -cne 'RestoreVerified') { throw 'Startup restoration was not verified.' }
            } finally {
                $state = & $control -Action Inspect -HyperVGuest
                if ($state.status -ceq 'Absent') {
                    $durable = Get-LabRecoveryScript $trialId
                    $restore = & $durable -Action Restore -Id $trialId -HyperVGuest -Confirm:$false
                    if ($restore.status -cne 'RestoreVerified') { throw 'Independent recovery did not verify the restored entry.' }
                }
            }
            return [pscustomobject]@{
                status='Verified'; language=$Language; entryPoint='Review startup'; target='Everything'
                disable='DisableVerified'; restore='RestoreVerified'
            }
        }
        return [pscustomobject]@{
            status=$ui.LabStatus.Tag
            direction=[string]$window.FlowDirection
            previewEnabled=$ui.Preview.IsEnabled
            applyEnabled=$ui.Apply.IsEnabled
            restoreEnabled=$ui.Restore.IsEnabled
        }
    } finally { $window.Close() }
}
$null = $window.ShowDialog()

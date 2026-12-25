#requires -Version 5.1
# Removes reviewed Store apps for the signed-in account only. Without names it lists what may be removed.
[CmdletBinding()]
param([ValidatePattern('^[A-Za-z0-9.,_-]{3,4000}$')][string]$Names)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# Promotional and rarely used apps. Photos, Calculator, Store, Terminal, codecs and Xbox sign-in stay out on purpose.
$removable = 'Clipchamp.Clipchamp','Microsoft.3DBuilder','Microsoft.549981C3F5F10','Microsoft.BingFinance','Microsoft.BingFoodAndDrink',
    'Microsoft.BingHealthAndFitness','Microsoft.BingNews','Microsoft.BingSearch','Microsoft.BingSports','Microsoft.BingTranslator','Microsoft.BingTravel',
    'Microsoft.BingWeather','Microsoft.Getstarted','Microsoft.Messaging','Microsoft.Microsoft3DViewer','Microsoft.MicrosoftJournal',
    'Microsoft.MicrosoftOfficeHub','Microsoft.MicrosoftSolitaireCollection','Microsoft.MicrosoftStickyNotes','Microsoft.MixedReality.Portal',
    'Microsoft.NetworkSpeedTest','Microsoft.Office.OneNote','Microsoft.Office.Sway','Microsoft.OneConnect','Microsoft.OutlookForWindows','Microsoft.People',
    'Microsoft.PowerAutomateDesktop','Microsoft.Print3D','Microsoft.SkypeApp','Microsoft.Todos','Microsoft.Windows.DevHome','Microsoft.WindowsFeedbackHub',
    'Microsoft.WindowsMaps','Microsoft.windowscommunicationsapps','Microsoft.YourPhone','Microsoft.ZuneVideo','MicrosoftCorporationII.MicrosoftFamily',
    'MicrosoftCorporationII.QuickAssist','MicrosoftTeams','MSTeams','MicrosoftWindows.CrossDevice','Microsoft.M365Companions',
    'king.com.CandyCrushSaga','king.com.CandyCrushSodaSaga','king.com.BubbleWitch3Saga','Facebook.Instagram','FACEBOOK.FACEBOOK','AmazonVideo.PrimeVideo',
    'Disney.37853FC22B2CE','4DF9E0F8.Netflix','BytedancePte.Ltd.TikTok','7EE7776C.LinkedInforWindows','AdobeSystemsIncorporated.AdobePhotoshopExpress'
if (!$Names) { return $removable }
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$wanted = @($Names.Split(',') | Select-Object -Unique)
if (@($wanted | Where-Object { $_ -cnotin $removable }).Count) { throw 'Only reviewed apps can be removed.' }
$result = [ordered]@{}
foreach ($name in $wanted) {
    try {
        $found = @(Get-AppxPackage -Name $name -ErrorAction Stop | Where-Object { $_.Name -ceq $name -and !$_.NonRemovable -and $_.SignatureKind -ne 'System' })
        foreach ($package in $found) { Remove-AppxPackage -Package $package.PackageFullName -ErrorAction Stop }
        $result[$name] = if (Get-AppxPackage -Name $name -ErrorAction Stop) { 'failed' } else { 'removed' }
    } catch { $result[$name] = 'failed' }
}
ConvertTo-Json -InputObject $result -Compress

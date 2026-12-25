#requires -Version 5.1
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. (Join-Path $PSScriptRoot 'DesktopUpdateProfile.ps1')
try {
    $result = & (Join-Path $PSScriptRoot 'WindowsUpdate.ps1')
    foreach ($row in $result.history) { $row.dateUtc=$row.dateUtc.ToString('o') }
} catch {
    $result=[pscustomobject]@{history=@();historyStatus='Unavailable';restartRequired=$null;restartStatus='Unavailable'}
}
# How old the virus definitions are. They matter most while Windows updates are off.
$defender = try { [int](Get-MpComputerStatus -ErrorAction Stop).AntivirusSignatureAge } catch { $null }
$result | Add-Member NoteProperty defenderDays $(if ($null -ne $defender -and $defender -lt 10000) { $defender } else { $null })
$result | Add-Member NoteProperty profileState (Read-UpdateProfile)
ConvertTo-Json -InputObject $result -Depth 5 -Compress

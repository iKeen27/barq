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
$result | Add-Member NoteProperty profileState (Read-UpdateProfile)
ConvertTo-Json -InputObject $result -Depth 5 -Compress

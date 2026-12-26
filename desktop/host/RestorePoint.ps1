# Runs elevated from the host. It creates one Windows restore point and proves that Windows really kept it.
# $ticket and $label come from the host. This file must stay free of double quotes.
$ErrorActionPreference = 'Stop'
$settings = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
$drive = $env:SystemDrive + '\'
try {
    $policy = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore' -ErrorAction SilentlyContinue
    if ($policy.DisableSR -eq 1 -or $policy.DisableConfig -eq 1) { exit 4 }
    if (!(Get-Command Checkpoint-Computer -ErrorAction SilentlyContinue)) { exit 6 }
    foreach ($name in 'VSS','swprv') {
        $service = Get-Service $name -ErrorAction SilentlyContinue
        if (!$service) { exit 6 }
        if ($service.StartType -eq 'Disabled') { exit 7 }
    }
    # The host says in its question that this turns protection on for the Windows drive. It has no effect when it is already on.
    Enable-ComputerRestore -Drive $drive
    $last = @(Get-ComputerRestorePoint | Sort-Object SequenceNumber)[-1].SequenceNumber
    # Windows quietly skips a second point within a day. The original limit goes back right after.
    $key = Get-Item $settings
    $had = $key.GetValueNames() -contains 'SystemRestorePointCreationFrequency'
    $old = $key.GetValue('SystemRestorePointCreationFrequency')
    try {
        Set-ItemProperty $settings SystemRestorePointCreationFrequency 0 -Type DWord
        Checkpoint-Computer -Description $label -RestorePointType MODIFY_SETTINGS
    } finally {
        if ($had) { Set-ItemProperty $settings SystemRestorePointCreationFrequency $old -Type DWord }
        else { Remove-ItemProperty $settings SystemRestorePointCreationFrequency }
    }
    $made = $null
    for ($i = 0; $i -lt 10 -and !$made; $i++) {
        $made = Get-ComputerRestorePoint | Where-Object { $_.Description -ceq $label -and $_.SequenceNumber -gt [int]$last } | Select-Object -First 1
        if (!$made) { Start-Sleep -Milliseconds 500 }
    }
    if (!$made) { exit 5 }
    $null = New-Item 'HKLM:\SOFTWARE\Barq' -Force:$false -ErrorAction SilentlyContinue
    $saved = @{ ticket=$ticket; name=$label; time=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
    Set-ItemProperty 'HKLM:\SOFTWARE\Barq' LastRestorePoint $saved -Type String
    exit 0
} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }

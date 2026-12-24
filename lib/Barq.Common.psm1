#requires -Version 5.1
Set-StrictMode -Version 2

function Get-BarqDataRoot {
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Barq'
}

function Get-BarqFullTweakFollowUp([string]$DataRoot,[string]$RecoveryRoot) {
    $items = [ordered]@{
        GameMode='GameModeRecovery'; BackgroundRecording='BackgroundRecordingRecovery'; XboxStartup='XboxStartupRecovery'
        FortniteGraphics='FortniteGraphicsRecovery'; PowerPlans='PowerPlanRecovery'
    }
    foreach ($id in $items.Keys) {
        $file = Join-Path (Join-Path $RecoveryRoot $items[$id]) 'Original.bin'
        $alternate = switch ($id) {
            'GameMode' { 'AbsentOriginal.bin' }
            'PowerPlans' { 'SelectedPlanOriginal.bin' }
        }
        if ([IO.File]::Exists($file) -or ($alternate -and
            [IO.File]::Exists((Join-Path (Split-Path -Parent $file) $alternate)))) {
            [pscustomobject]@{target=$id; label='FullTweakReviewRecovery'}
        }
    }
    foreach ($id in 'PcieAc','PcieDc','DisplayTimeoutAc','DisplayTimeoutDc','PointerPrecision','SysMain','Mpo') {
        if ([IO.File]::Exists((Join-Path $RecoveryRoot "GamingRecovery\$id\Original.bin"))) {
            [pscustomobject]@{target=$id; label='FullTweakReviewRecovery'}
        }
    }
    foreach ($id in 'EthernetEee','EthernetGreen','EthernetUltraLow','EthernetInterrupt') {
        $folder = Join-Path $RecoveryRoot "EthernetRecovery\$id"
        $pending = Get-ChildItem -LiteralPath $folder -Directory -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -match '^[a-f0-9-]{36}$' -and [IO.File]::Exists((Join-Path $_.FullName 'Original.bin'))
        } | Select-Object -First 1
        if ($pending) { [pscustomobject]@{target=$id; label='FullTweakReviewRecovery'} }
    }
    if ([IO.File]::Exists((Join-Path $DataRoot 'Hags\Baseline.json'))) {
        [pscustomobject]@{target='Hags'; label='FullTweakCheckHags'}
    }
}

function Read-BarqLanguage([string]$DataRoot) {
    try {
        $path = Join-Path $DataRoot 'language.txt'
        if ([IO.File]::Exists($path) -and [IO.FileInfo]::new($path).Length -le 8) {
            if ([IO.File]::ReadAllText($path).Trim() -ceq 'ar') { return 'ar' }
        }
    } catch {}
    return 'en'
}

function Write-BarqLanguage([string]$DataRoot, [ValidateSet('en','ar')][string]$Language) {
    $null = [IO.Directory]::CreateDirectory($DataRoot)
    [IO.File]::WriteAllText((Join-Path $DataRoot 'language.txt'), $Language)
}

function Write-BarqError([string]$DataRoot, [string]$Operation, [System.Exception]$Exception) {
    try {
        $null = [IO.Directory]::CreateDirectory($DataRoot)
        $path = Join-Path $DataRoot 'Barq-errors.log'
        $line = '{0:o} {1} {2} 0x{3:X8}' -f [datetime]::UtcNow, $Operation, $Exception.GetType().Name, $Exception.HResult
        if (![IO.File]::Exists($path) -or [IO.FileInfo]::new($path).Length -lt 262144) {
            [IO.File]::AppendAllText($path, $line + [Environment]::NewLine)
        }
    } catch {}
}

function Get-BarqProperty($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    if ($Object -is [Collections.IDictionary]) { return $Object[$Name] }
    $property = $Object.PSObject.Properties[$Name]
    if ($property) { return $property.Value }
}

function Get-BarqFailureStatus([Management.Automation.ErrorRecord]$Record) {
    if ($Record.CategoryInfo.Category -in 'PermissionDenied','SecurityError' -or
        $Record.Exception -is [UnauthorizedAccessException] -or
        $Record.Exception.HResult -in -2147024891,-2147217405) { return 'AccessDenied' }
    return 'Unavailable'
}

Export-ModuleMember -Function Get-BarqDataRoot,Get-BarqFullTweakFollowUp,Read-BarqLanguage,Write-BarqLanguage,Write-BarqError,Get-BarqProperty,Get-BarqFailureStatus

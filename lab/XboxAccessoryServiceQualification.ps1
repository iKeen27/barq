#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidateSet('Preview','Start','Stop','Restore')][string]$Action='Preview',
    [ValidatePattern('^[A-F0-9]{64}:(Running|Stopped)$')][string]$Expected
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$serviceName = 'XboxGipSvc'
$root = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'BarqXboxServiceLab'
$backup = Join-Path $root 'Original.json'
$trustedSids = 'S-1-5-18','S-1-5-32-544'
$system = [Environment]::SystemDirectory
$activeStates = 'Running','Stopped'

function Assert-ProtectedLabPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Lab paths must not use redirection: $Path"
    }
    $acl = Get-Acl -LiteralPath $Path
    $owner = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
    $writeRights = [Security.AccessControl.FileSystemRights](
        [Security.AccessControl.FileSystemRights]::Write -bor
        [Security.AccessControl.FileSystemRights]::Delete -bor
        [Security.AccessControl.FileSystemRights]::DeleteSubdirectoriesAndFiles -bor
        [Security.AccessControl.FileSystemRights]::ChangePermissions -bor
        [Security.AccessControl.FileSystemRights]::TakeOwnership)
    $access = $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])
    if ($owner -notin $trustedSids -or !$access.Count -or @($access | Where-Object {
        $_.AccessControlType -eq 'Allow' -and ($_.FileSystemRights -band $writeRights) -and
            $_.IdentityReference.Value -notin $trustedSids
    }).Count) { throw "Lab path has an untrusted owner or writer: $Path" }
}

$version = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
if ([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or
    [int]$version.CurrentBuild -notin 26100,26200 -or $version.EditionID -notin 'Core','Professional') {
    throw 'This qualification script requires Windows 11 Home or Pro x64 on a target build.'
}
if ($PSCommandPath -ine (Join-Path $root 'XboxAccessoryServiceQualification.ps1')) {
    throw 'Use the administrator-controlled lab copy described in the lab README.'
}
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    if (!([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Open an authorized lab administrator console before invoking this script.'
    }
} finally { $identity.Dispose() }
if ((Get-Item -LiteralPath (Split-Path -Parent $root) -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'The Program Files folder is redirected.'
}
Assert-ProtectedLabPath $root
Assert-ProtectedLabPath $PSCommandPath

$boot = 'boot-' + (Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 4).LastBootUpTime.ToUniversalTime().Ticks
$machine = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid
$serviceKeyPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$serviceName"

function Get-LabServiceState {
    $service = Get-Service -Name $serviceName
    $dependency = @()
    $dependent = @()
    try {
        $serviceKey = Get-Item -LiteralPath $serviceKeyPath
        $parameters = Get-Item -LiteralPath (Join-Path $serviceKeyPath 'Parameters')
        $image = [Environment]::ExpandEnvironmentVariables([string]$serviceKey.GetValue('ImagePath'))
        $dll = Join-Path $system 'XboxGipSvc.dll'
        $hostPattern = '^"?' + [regex]::Escape((Join-Path $system 'svchost.exe')) + '"? -k [A-Za-z0-9_]+(?: -p)?$'
        if ($image -notmatch $hostPattern -or
            [Environment]::ExpandEnvironmentVariables([string]$parameters.GetValue('ServiceDll')) -ine $dll -or
            [int]$serviceKey.GetValue('Start') -notin 2,3 -or $serviceKey.GetValue('DependOnGroup')) {
            throw 'The service identity or configuration is outside the lab scope.'
        }
        $signature = Get-AuthenticodeSignature -LiteralPath $dll
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '^CN=Microsoft (Windows|Corporation)(,|$)') {
            throw 'Could not verify the Microsoft service binary.'
        }
        $dependency = @($service.ServicesDependedOn)
        $dependent = @($service.DependentServices)
        $registry = @(foreach ($key in @($serviceKey) + @(Get-ChildItem -LiteralPath $serviceKeyPath -Recurse | Sort-Object Name)) {
            $values = @(foreach ($name in $key.GetValueNames() | Sort-Object) {
                [ordered]@{name=$name; type=[string]$key.GetValueKind($name)
                    value=$key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)}
            })
            [ordered]@{key=$key.Name; values=$values}
        })
        $fingerprint = [ordered]@{
            machine=$machine; boot=$boot; registry=$registry
            dllHash=(Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash
            requires=@($dependency | ForEach-Object ServiceName | Sort-Object)
            dependents=@($dependent | ForEach-Object ServiceName | Sort-Object)
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes(($fingerprint | ConvertTo-Json -Depth 10 -Compress))
            $digest = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')
        } finally { $sha.Dispose() }
        $runtime = [string]$service.Status
        [pscustomobject]@{
            digest=$digest; runtime=$runtime; startMode=[string]$service.StartType
            token=$(if ($runtime -cin $activeStates) {"${digest}:$runtime"})
            canStart=($runtime -ceq 'Stopped' -and !@($dependency | Where-Object Status -ne 'Running').Count)
            canStop=($runtime -ceq 'Running' -and $service.CanStop -and !@($dependent | Where-Object Status -ne 'Stopped').Count)
        }
    } finally {
        foreach ($controller in $dependent + $dependency + @($service)) { $controller.Dispose() }
    }
}

function Read-LabRecovery {
    $file = Get-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue
    if (!$file) { return }
    Assert-ProtectedLabPath $backup
    if ($file.PSIsContainer -or $file.Length -gt 4096) { throw 'Invalid lab recovery file.' }
    $record = [IO.File]::ReadAllText($backup) | ConvertFrom-Json
    if ($record.service -cne $serviceName -or $record.machine -cne $machine -or $record.boot -cne $boot -or
        $record.digest -cnotmatch '^[A-F0-9]{64}$' -or $record.original -cnotin $activeStates -or
        $record.applied -cnotin $activeStates -or $record.original -ceq $record.applied) {
        throw 'Recovery does not match this service, machine or Windows session.'
    }
    $record
}

function Set-LabRecoveryOwner([string]$Path) {
    $acl = Get-Acl -LiteralPath $Path
    $acl.SetOwner([Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
    Set-Acl -LiteralPath $Path -AclObject $acl
    Assert-ProtectedLabPath $Path
}

function Set-LabRuntime([string]$State) {
    $operation = if ($State -ceq 'Running') { 'start' } else { 'stop' }
    $engine = Join-Path $system 'sc.exe'
    & $engine $operation $serviceName | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Windows refused the service operation ($LASTEXITCODE). Recovery was retained." }
    $service = Get-Service -Name $serviceName
    try { $service.WaitForStatus($State,[TimeSpan]::FromSeconds(8)) } finally { $service.Dispose() }
}

if ($Action -eq 'Preview') {
    $record = Read-LabRecovery
    [pscustomobject]@{service=$serviceName; build=[int]$version.CurrentBuild
        observation=(Get-LabServiceState); recovery=$record}
    return
}

if (!$Expected) { throw 'A fresh Preview token is required.' }
if (!$PSCmdlet.ShouldProcess("$serviceName ($Expected)",$Action)) { return }
$lockPath = Join-Path $root 'Operation.lock'
Assert-ProtectedLabPath $lockPath
$lock = [IO.File]::Open($lockPath,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $record = Read-LabRecovery
    $original = Get-LabServiceState
    if ($Expected -cne $original.token) { throw 'Service state changed after preview.' }
    if ($Action -eq 'Restore') {
        if (!$record) { throw 'There is no saved session state.' }
        if ($record.digest -cne $original.digest -or $original.runtime -cnotin $record.original,$record.applied) {
            throw 'Service state or configuration conflicts with the saved session.'
        }
        $desired = $record.original
    } else {
        $desired = if ($Action -eq 'Start') { 'Running' } else { 'Stopped' }
        if ($record) { throw 'Restore the saved session state before a new change.' }
        if ($original.runtime -ceq $desired) {
            return [pscustomobject]@{service=$serviceName; result='AlreadyObserved'; runtime=$original.runtime}
        }
    }
    if (($original.runtime -cne $desired) -and
        (($desired -ceq 'Running' -and !$original.canStart) -or ($desired -ceq 'Stopped' -and !$original.canStop))) {
        throw 'The transition is unavailable or would affect a service dependency.'
    }
    if ($Action -ne 'Restore') {
        $saved = [ordered]@{service=$serviceName; machine=$machine; boot=$boot; digest=$original.digest
            original=$original.runtime; applied=$desired}
        $file = Join-Path $root ('Original-' + [guid]::NewGuid().ToString('N') + '.tmp')
        $bytes = [Text.Encoding]::UTF8.GetBytes(($saved | ConvertTo-Json -Compress))
        $stream = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
        Set-LabRecoveryOwner $file
        [IO.File]::Move($file,$backup)
    }
    $fresh = Get-LabServiceState
    if ($fresh.token -cne $Expected -or
        ($fresh.runtime -cne $desired -and
            (($desired -ceq 'Running' -and !$fresh.canStart) -or ($desired -ceq 'Stopped' -and !$fresh.canStop)))) {
        throw 'Service state or dependency eligibility changed before the operation. Recovery was retained.'
    }
    if ($fresh.runtime -cne $desired) { Set-LabRuntime $desired }
    $verified = Get-LabServiceState
    if ($verified.digest -cne $original.digest -or $verified.runtime -cne $desired) {
        throw 'The service postcondition could not be verified. Recovery was retained.'
    }
    if ($Action -eq 'Restore') {
        [IO.File]::Move($backup,(Join-Path $root ('Restored-' + [guid]::NewGuid().ToString('N') + '.json')))
    }
    [pscustomobject]@{service=$serviceName; result='Verified'; runtime=$verified.runtime; startMode=$verified.startMode}
} finally { $lock.Dispose() }

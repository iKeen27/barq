#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Catalog','Verify','Run','OpenPage','OpenGuide')][string]$Action = 'Catalog',
    [string]$Id,
    [string]$Path
)

$ErrorActionPreference = 'Stop'
$catalog = @(
    [pscustomobject]@{id='PresentMon'; name='PresentMon CLI'; mode='Bundled'; version='2.3.1 x64'; file='PresentMon-2.3.1-x64.exe'
        sha256='364E5D98D4D134BD54DD25C22ED2CA2F4883F8BC3ED6502BEE0C151E3436D30C'; guide=$null
        url='https://github.com/GameTechDev/PresentMon/blob/v2.3.1/README-ConsoleApplication.md'}
    [pscustomobject]@{id='Autoruns'; name='Autoruns'; mode='Local'; version='14.3 x64'; file='Autoruns64.exe'
        sha256='D8DEB836731FDF760898B377347CA4FF57E750C09F07E2CBAAB43B0060A89DCE'; guide=$null
        url='https://learn.microsoft.com/en-us/sysinternals/downloads/autoruns'}
    [pscustomobject]@{id='ProcessExplorer'; name='Process Explorer'; mode='Local'; version='17.21 x64'; file='procexp64.exe'
        sha256='425C773CF1AE99F79616493CBD60C2B7FA9941FF5854EA0D71B2549D59703429'; guide=$null
        url='https://learn.microsoft.com/en-us/sysinternals/downloads/process-explorer'}
    [pscustomobject]@{id='Ooshutup'; name='O&O ShutUp10 Free'; mode='Page'; guide='https://manuals.oo-software.com/ooshutup10/docs/common-features/undo-history/'
        url='https://www.oo-software.com/en/download/current/ooshutup10'}
    [pscustomobject]@{id='CrystalDiskInfo'; name='CrystalDiskInfo ZIP'; mode='Page'; guide=$null
        url='https://crystalmark.info/en/software/CrystalDiskInfo/'}
    [pscustomobject]@{id='UsbTreeView'; name='UsbTreeView'; mode='Page'; guide=$null
        url='https://www.uwe-sieber.de/usbtreeview_e.html#download'}
    [pscustomobject]@{id='LibreHardwareMonitor'; name='Libre Hardware Monitor'; mode='Page'; guide=$null
        url='https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases'}
    [pscustomobject]@{id='WizTree'; name='WizTree Portable'; mode='Page'; guide='https://diskanalyzer.com/eula'
        url='https://diskanalyzer.com/download'}
)
if ($Action -eq 'Catalog') { return $catalog }

$tool = $catalog | Where-Object id -CEQ $Id
if (!$tool) { throw 'Select an exact tool ID from the Barq catalog.' }
if ($Action -in 'OpenPage','OpenGuide') {
    $url = if ($Action -eq 'OpenGuide') { $tool.guide } else { $tool.url }
    if (!$url) { throw 'This tool has no separate guide.' }
    Start-Process -FilePath $url
    return
}
if ($tool.mode -eq 'Page') { throw 'This entry only opens the vendor page.' }
if ($tool.mode -eq 'Bundled') {
    if ($Path) { throw 'This tool uses the bundled executable.' }
    $Path = Join-Path (Join-Path $PSScriptRoot 'vendor\PresentMon') $tool.file
}
if (!$Path -or ![IO.File]::Exists($Path)) { return [pscustomobject]@{status='PortableMissing'} }
$item = Get-Item -LiteralPath $Path
if ($item.Name -ine $tool.file) { return [pscustomobject]@{status='PortableInvalid'} }

# Keep the verified executable open without write or delete sharing until Windows starts it.
$stream = [IO.File]::Open($item.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $digest = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
    finally { $sha.Dispose() }
    if ($digest -cne $tool.sha256) {
        return [pscustomobject]@{status='PortableInvalid'}
    }
    if ($Action -eq 'Verify') { return [pscustomobject]@{status='PortableVerified'} }
    if ($tool.mode -eq 'Bundled') {
        $launch = [Diagnostics.ProcessStartInfo]::new($item.FullName,'--help')
        $launch.UseShellExecute = $false
        $launch.CreateNoWindow = $true
        $launch.RedirectStandardOutput = $true
        $launch.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($launch)
        try {
            $stdout = $process.StandardOutput.ReadToEndAsync()
            $stderr = $process.StandardError.ReadToEndAsync()
            if (!$process.WaitForExit(10000)) {
                $process.Kill()
                throw 'PresentMon CLI help timed out.'
            }
            $help = ($stdout.Result + $stderr.Result).TrimEnd()
            # PresentMon 2.3.1 writes normal help to stderr and exits with code 1.
            if ($process.ExitCode -notin 0,1 -or $help -notmatch '^PresentMon 2\.3\.1\r?\n' -or
                $help -notmatch '(?m)^Capture Target Options:') { throw 'PresentMon CLI help failed.' }
            return [pscustomobject]@{status='PortableHelp'; text=$help}
        } finally { $process.Dispose() }
    }
    Start-Process -FilePath $item.FullName -WorkingDirectory $item.DirectoryName
    return [pscustomobject]@{status='PortableStarted'}
} finally { $stream.Dispose() }

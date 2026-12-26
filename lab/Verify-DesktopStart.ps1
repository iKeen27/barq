#requires -Version 5.1
# Disposable machines only. Opens the packaged window, checks its WebView2 process and saves a screenshot.
param([Parameter(Mandatory)][string]$Package,[Parameter(Mandatory)][string]$Screenshot)
$ErrorActionPreference = 'Stop'
if (!$env:GITHUB_ACTIONS) { throw 'Run this check on a disposable build machine.' }
Add-Type -AssemblyName System.Drawing,System.Windows.Forms
$app = Start-Process -FilePath (Join-Path (Resolve-Path -LiteralPath $Package).ProviderPath 'Barq.exe') -PassThru
try {
    $browser = $null
    foreach ($attempt in 1..30) {
        Start-Sleep -Seconds 1
        $app.Refresh()
        if ($app.HasExited) { throw "Barq closed during startup with code $($app.ExitCode)." }
        $browser = Get-CimInstance Win32_Process -Filter "ParentProcessId=$($app.Id) AND Name='msedgewebview2.exe'" | Select-Object -First 1
        if ($browser -and $app.MainWindowHandle -ne [IntPtr]::Zero) { break }
    }
    if (!$browser) { throw 'The WebView2 process did not start.' }
    # First the loading screen, then the open application. Loading ends after 15 seconds at the latest.
    foreach ($shot in @(0,'-first.png'),@(2,'-loading.png'),@(2,'-loading2.png'),@(26,'.png')) {
        Start-Sleep -Seconds $shot[0]
        $area = [Windows.Forms.Screen]::PrimaryScreen.Bounds
        $image = [Drawing.Bitmap]::new($area.Width,$area.Height)
        $graphics = [Drawing.Graphics]::FromImage($image)
        $graphics.CopyFromScreen($area.Location,[Drawing.Point]::Empty,$area.Size)
        $image.Save($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(($Screenshot -replace '\.png$',$shot[1])))
        $graphics.Dispose(); $image.Dispose()
    }
    if ($app.HasExited) { throw 'Barq closed after startup.' }
    "Started with $($browser.ExecutablePath)"
} finally { if (!$app.HasExited) { & taskkill.exe /PID $app.Id /T /F | Out-Null } }
# A child that ended by itself makes taskkill complain. It says nothing about Barq.
$global:LASTEXITCODE = 0

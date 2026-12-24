@echo off
setlocal
set "BARQ_PREVIEW_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "BARQ_PREVIEW_POWERSHELL=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%BARQ_PREVIEW_POWERSHELL%" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Start-CleanupPreview.ps1" %*
set "BARQ_PREVIEW_EXIT=%ERRORLEVEL%"
if not "%BARQ_PREVIEW_EXIT%"=="0" if "%~1"=="" pause
exit /b %BARQ_PREVIEW_EXIT%

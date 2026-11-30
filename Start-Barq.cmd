@echo off
setlocal
set "BARQ_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "BARQ_POWERSHELL=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%BARQ_POWERSHELL%" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Start-Barq.ps1" %*
set "BARQ_EXIT=%ERRORLEVEL%"
if not "%BARQ_EXIT%"=="0" if "%~1"=="" pause
exit /b %BARQ_EXIT%

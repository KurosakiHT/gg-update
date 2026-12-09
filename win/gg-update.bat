@echo off
rem One-click launcher for gg-update.ps1 in the same folder. Arguments are passed on (e.g. -l).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dpn0.ps1" %*
set "RC=%ERRORLEVEL%"
rem Keep the window open when started by double-click, so the result can be read.
echo(%CMDCMDLINE% | find /i " /c" >nul && pause
exit /b %RC%

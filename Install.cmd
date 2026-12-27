@echo off
setlocal
set "BL2_LOCATION=%~1"
if defined BL2_LOCATION (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0scripts\BL2.ps1" -Action Install -GameRoot "%BL2_LOCATION%"
) else (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0scripts\BL2.ps1" -Action Install
)
set "BL2_STATUS=%errorlevel%"
pause
exit /b %BL2_STATUS%

@echo off
setlocal
echo FastSwap hook repair
echo.
echo Close all WoW and Ebonhold launcher windows before continuing.
echo This repairs the hook in this game installation. It does not launch the game.
echo.
pause
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Sync-FastSwapGlue.ps1" -Force
if errorlevel 1 goto failed
echo.
echo Repair completed. Start Ebonhold with FastSwap enabled and try Swap.
pause
exit /b 0
:failed
echo.
echo Repair failed. Read the error above and check the installation instructions.
pause
exit /b 1

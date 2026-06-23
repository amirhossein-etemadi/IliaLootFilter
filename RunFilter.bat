@echo off
:: ============================================================================
:: PoE2 Economy Loot Filter Generator — Double-Click Launcher
:: ============================================================================
:: This launcher runs poe2-filter-gen.ps1 with -ExecutionPolicy Bypass so you
:: never need to change your system's PowerShell execution policy.
::
:: All your friends need to do is double-click THIS file.
:: ============================================================================

title PoE2 Filter Generator

:: Move to the folder this .bat file lives in (so the .ps1 can find its cache)
cd /d "%~dp0"

:: Check that the script exists next to this launcher
if not exist "poe2-filter-gen.ps1" (
    echo.
    echo  ERROR: poe2-filter-gen.ps1 was not found in this folder.
    echo  Make sure RunFilter.bat and poe2-filter-gen.ps1 are in the same folder.
    echo.
    pause
    exit /b 1
)

:: Run the generator via Windows PowerShell 5.1 (always ships with Windows 10/11)
powershell.exe -NoLogo -ExecutionPolicy Bypass -File "poe2-filter-gen.ps1"

:: If PowerShell failed to launch (very unusual), tell the user
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo  PowerShell exited with error code %ERRORLEVEL%.
    echo  If you saw an error inside the script, that message above explains it.
    echo.
    pause
)

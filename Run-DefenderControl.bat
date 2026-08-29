@echo off
:: WinProtectStopper - Defender & Performance Control Runner
:: Right-click this file -> "Run as Administrator"

:: Quick admin check
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo ERROR: Administrator privileges required.
    echo Right-click this file and select "Run as administrator".
    echo.
    pause
    exit /b 1
)

:: Run the PowerShell script with -NoExit so the window stays open
powershell -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0Stop-Defender.ps1"


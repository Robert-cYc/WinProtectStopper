<#
.SYNOPSIS
    Turn off Windows Defender Tamper Protection (registry fallback).
.DESCRIPTION
    Tries the official cmdlet first, then falls back to registry edit.
    Requires Administrator rights. Only use on your own PC.
.NOTES
    This lowers security. Microsoft blocks the cmdlet for non-troubleshooting use.
#>
param()

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERROR: Must run as Administrator." -ForegroundColor Red
    exit 1
}

Write-Host "Attempting to turn off Tamper Protection..." -ForegroundColor Yellow

# Method 1: official cmdlet (usually blocked with 0x80004001)
try {
    Set-MpPreference -DisableTamperProtection $true -ErrorAction Stop
    Write-Host "Tamper Protection: OFF (cmdlet succeeded)" -ForegroundColor Green
    exit 0
} catch {
    Write-Host "Cmdlet blocked (expected): $($_.Exception.Message)" -ForegroundColor DarkGray
}

# Method 2: registry edit (may work depending on Windows version / ACL)
$regPath = "HKLM:\SOFTWARE\Microsoft\Windows Defender\Features"
try {
    if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }
    Set-ItemProperty -Path $regPath -Name "TamperProtection" -Value 5 -Type DWord -Force -ErrorAction Stop
    Write-Host "Registry set: TamperProtection = 5 (disabled)" -ForegroundColor Green

    # Also try the Defender registry root
    $regPath2 = "HKLM:\SOFTWARE\Microsoft\Windows Defender"
    if (Test-Path $regPath2) {
        Set-ItemProperty -Path $regPath2 -Name "TamperProtection" -Value 5 -Type DWord -Force -ErrorAction SilentlyContinue
    }

    Write-Host "Done. Reboot may be needed for full effect." -ForegroundColor Yellow
} catch {
    Write-Host "Registry edit failed (Windows may protect this key): $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Manual steps: Windows Security -> Virus & threat protection -> Manage settings -> Tamper Protection -> Off" -ForegroundColor Cyan
}

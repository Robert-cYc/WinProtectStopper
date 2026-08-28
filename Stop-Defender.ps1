<#
.SYNOPSIS
    Interactive menu to stop or start Microsoft Defender, telemetry, and
    background services that impact performance.

.DESCRIPTION
    Presents a menu allowing the user to choose between stopping or
    starting Windows Defender, telemetry/data-collection services, Windows
    Search indexing, background transfer services, Xbox Live services, and
    Windows Update.  Must be run as Administrator.

.NOTES
    On Windows 10/11 with Tamper Protection enabled, some of these actions
    will be blocked by the OS.  Tamper Protection should be turned off
    manually via Windows Security -> Virus & threat protection ->
    Manage settings -> Tamper Protection before running this script.
#>

param()

# ---------------------------------------------------------------
#  Config
# ---------------------------------------------------------------
$AppTitle = "WinProtectStopper"
$Version  = "1.0"

# Service definitions - categorized for clarity and safety
# Note: MsMpEng is the process name; the service is "WinDefend"
$Services = @(
    # Security services (stopping reduces protection - use with caution)
    @{ Name = "WinDefend";          Display = "Windows Defender Antivirus Service"       },
    @{ Name = "Sense";              Display = "Microsoft Defender ATP Service"           },
    @{ Name = "WdnMod";             Display = "Windows Defender Audit Service"           },

    # Telemetry / Data collection (safe to stop for privacy + performance)
    @{ Name = "DiagTrack";          Display = "Connected User Experiences and Telemetry"  },
    @{ Name = "DcpSvc";             Display = "Data Collection Publishing Service"         },

    # Background / Performance (safe to stop, minor functional impact)
    @{ Name = "WSearch";            Display = "Windows Search (indexing)"                },
    @{ Name = "SysMain";            Display = "SysMain (Superfetch)"                     },
    @{ Name = "FontCache";          Display = "Windows Font Cache"                      },
    @{ Name = "BITS";               Display = "Background Intelligent Transfer"          },
    @{ Name = "dmwappushservice";   Display = "WAP Push Message Routing"                 },
    @{ Name = "WMPNetworkSvc";      Display = "Windows Media Player Network"             },
    @{ Name = "DoSvc";              Display = "Delivery Optimization Service"            },

    # Windows Update (stops auto-updates)
    @{ Name = "wuauserv";           Display = "Windows Update"                          },
    @{ Name = "WaaSMedicSvc";       Display = "Windows Update Medic Service"            },

    # Xbox / Gaming (safe to stop if you don't game on this PC)
    @{ Name = "XblAuthManager";     Display = "Xbox Live Auth Manager"                  },
    @{ Name = "XblGameSave";        Display = "Xbox Live Game Save"                     },
    @{ Name = "XboxNetApiSvc";      Display = "Xbox Live Networking Service"            },

    # Input / Hardware (stop if not needed)
    @{ Name = "TabletInputService"; Display = "Touch Keyboard and Handwriting Panel"     },
    @{ Name = "Spooler";            Display = "Print Spooler"                           },
    @{ Name = "bthserv";            Display = "Bluetooth Support Service"               },

    # Other background services (minimal impact when stopped)
    @{ Name = "WdtWinSAT";          Display = "Windows System Assessment Tool"          },
    @{ Name = "RetailDemo";         Display = "Windows Retail Demo"                     }
)

# ---------------------------------------------------------------
#  Helpers
# ---------------------------------------------------------------

function Show-Banner {
    Clear-Host
    Write-Host ""
    Write-Host "  +========================================================+" -ForegroundColor Cyan
    Write-Host "  |                                                        |" -ForegroundColor Cyan
    Write-Host ("  |   {0} v{1}                                |" -f $AppTitle, $Version) -ForegroundColor Cyan
    Write-Host "  |   Microsoft Defender and Performance Control           |" -ForegroundColor Cyan
    Write-Host "  |                                                        |" -ForegroundColor Cyan
    Write-Host "  +========================================================+" -ForegroundColor Cyan
    Write-Host ""
}

function Pause-ForKey {
    Write-Host "`n  Press any key to continue..." -ForegroundColor Gray
    try {
        if ($Host.Name -eq 'ConsoleHost' -and $Host.UI.RawUI) {
            $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        }
        else {
            cmd /c pause | Out-Null
        }
    }
    catch {
        cmd /c pause | Out-Null
    }
}

function Get-ServiceStatusColor {
    param([string]$Status)
    switch ($Status) {
        "Running"  { return "Green"   }
        "Stopped"  { return "DarkGray" }
        "Starting" { return "Yellow"  }
        "Stopping" { return "Yellow"  }
        default    { return "Gray"    }
    }
}

function Show-CurrentStatus {
    Write-Host "`n  Current Service Status:" -ForegroundColor DarkYellow
    Write-Host "  +---------------------------+----------+----------+" -ForegroundColor DarkGray
    Write-Host "  | Service                   | Status   | Start    |" -ForegroundColor DarkGray
    Write-Host "  +---------------------------+----------+----------+" -ForegroundColor DarkGray

    foreach ($svc in $Services) {
        try {
            $s = Get-Service -Name $svc.Name -ErrorAction Stop
            $statusColor = Get-ServiceStatusColor -Status $s.Status
            $startup = (Get-CimInstance -ClassName Win32_Service -Filter "Name='$($svc.Name)'" -ErrorAction SilentlyContinue).StartMode
            if (-not $startup) { $startup = "N/A" }

            $displayName = $svc.Display
            if ($displayName.Length -gt 25) { $displayName = $displayName.Substring(0, 22) + "..." }

            Write-Host ("  | " + $displayName.PadRight(25) + " | ") -NoNewline
            Write-Host $s.Status.PadRight(8) -NoNewline -ForegroundColor $statusColor
            Write-Host (" | " + $startup.PadRight(8) + " |") -ForegroundColor DarkGray
        }
        catch {
            $displayName = $svc.Display
            if ($displayName.Length -gt 25) { $displayName = $displayName.Substring(0, 22) + "..." }
            Write-Host ("  | " + $displayName.PadRight(25) + " | Not Found | N/A       |") -ForegroundColor DarkGray
        }
    }
    Write-Host "  +---------------------------+----------+----------+" -ForegroundColor DarkGray
    Write-Host ""
}

# ---------------------------------------------------------------
#  Must be elevated
# ---------------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal] `
            [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(`
            [Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Show-Banner
    Write-Host "  ERROR: This script must be run as Administrator." -ForegroundColor Red
    Write-Host "  Right-click PowerShell -> Run as Administrator then re-run." -ForegroundColor Yellow
    Write-Host "  Alternatively, right-click Run-DefenderControl.bat -> Run as administrator" -ForegroundColor Yellow
    Write-Host ""
    Pause-ForKey
    exit 1
}

# ---------------------------------------------------------------
#  Core functions
# ---------------------------------------------------------------

function Stop-DefenderServices {
    Show-Banner
    Show-CurrentStatus

    Write-Host "  WARNING: Stopping these services will:" -ForegroundColor Yellow
    Write-Host "    * Disable Windows Defender antivirus protection" -ForegroundColor Yellow
    Write-Host "    * Disable Windows Update automatic updates" -ForegroundColor Yellow
    Write-Host "    * Disable Windows Search indexing" -ForegroundColor Yellow
    Write-Host "    * Disable Xbox Live and gaming services" -ForegroundColor Yellow
    Write-Host ""

    $confirm = Read-Host "  Type YES to confirm you want to stop ALL services"
    if ($confirm -ne 'YES') {
        Write-Host "  Cancelled." -ForegroundColor Gray
        Pause-ForKey
        return
    }

    Write-Host "`n  Stopping services..." -ForegroundColor Yellow
    $stopped = @()
    $already = @()
    $skipped = @()
    $failed  = @()

    foreach ($svc in $Services) {
        $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $service) {
            Write-Host ("  [ ] {0} -> not installed on this system" -f $svc.Display) -ForegroundColor DarkGray
            $skipped += $svc.Display
            continue
        }

        try {
            Write-Host ("  [+] {0}" -f $svc.Display) -NoNewline
            Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction SilentlyContinue

            if ($service.Status -ne "Stopped") {
                Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
                Write-Host " -> stopped" -ForegroundColor Green
                $stopped += $svc.Display
            } else {
                Write-Host " -> already stopped" -ForegroundColor DarkGray
                $already += $svc.Display
            }
        }
        catch {
            Write-Host ("  [-] {0} -> error: {1}" -f $svc.Display, $_.Exception.Message) -ForegroundColor Red
            $failed += $svc.Display
        }
    }

    # Disable real-time monitoring via Defender module
    try {
        Set-MpPreference -DisableRealtimeMonitoring $true -ErrorAction Stop
        Write-Host "`n  Real-time monitoring: " -NoNewline
        Write-Host "Disabled" -ForegroundColor Green
    }
    catch {
        Write-Host "`n  Real-time monitoring: " -NoNewline
        Write-Host "Could not disable (Defender module not available)" -ForegroundColor Red
    }

    # Disable behavior monitoring
    try {
        Set-MpPreference -DisableBehaviorMonitoring $true -ErrorAction SilentlyContinue
    }
    catch {}

    # Summary
    Write-Host "`n  --- Summary ---" -ForegroundColor DarkGray
    Write-Host ("  Stopped:         {0}" -f $stopped.Count) -ForegroundColor Green
    Write-Host ("  Already stopped: {0}" -f $already.Count) -ForegroundColor DarkGray
    if ($skipped.Count -gt 0) {
        Write-Host ("  Skipped (not installed): {0}" -f $skipped.Count) -ForegroundColor DarkGray
    }
    Write-Host ("  Failed:          {0}" -f $failed.Count) -ForegroundColor Red
    Write-Host "  ----------------" -ForegroundColor DarkGray

    Write-Host "`n  Press any key to return to menu..." -ForegroundColor Gray
    Pause-ForKey
}

function Start-DefenderServices {
    Show-Banner
    Show-CurrentStatus

    Write-Host "  Starting all services and restoring defaults..." -ForegroundColor Yellow
    $started = @()
    $already = @()
    $skipped = @()
    $failed  = @()

    foreach ($svc in $Services) {
        $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $service) {
            Write-Host ("  [ ] {0} -> not installed on this system" -f $svc.Display) -ForegroundColor DarkGray
            $skipped += $svc.Display
            continue
        }

        try {
            Write-Host ("  [+] {0}" -f $svc.Display) -NoNewline
            Set-Service -Name $svc.Name -StartupType Automatic -ErrorAction SilentlyContinue

            if ($service.Status -ne "Running") {
                Start-Service -Name $svc.Name -ErrorAction SilentlyContinue
                Write-Host " -> started" -ForegroundColor Green
                $started += $svc.Display
            } else {
                Write-Host " -> already running" -ForegroundColor DarkGray
                $already += $svc.Display
            }
        }
        catch {
            Write-Host ("  [-] {0} -> error: {1}" -f $svc.Display, $_.Exception.Message) -ForegroundColor Red
            $failed += $svc.Display
        }
    }

    # Re-enable real-time monitoring
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop
        Write-Host "`n  Real-time monitoring: " -NoNewline
        Write-Host "Enabled" -ForegroundColor Green
    }
    catch {
        Write-Host "`n  Real-time monitoring: " -NoNewline
        Write-Host "Could not re-enable" -ForegroundColor Red
    }

    # Summary
    Write-Host "`n  --- Summary ---" -ForegroundColor DarkGray
    Write-Host ("  Started:         {0}" -f $started.Count) -ForegroundColor Green
    Write-Host ("  Already running: {0}" -f $already.Count) -ForegroundColor DarkGray
    if ($skipped.Count -gt 0) {
        Write-Host ("  Skipped (not installed): {0}" -f $skipped.Count) -ForegroundColor DarkGray
    }
    Write-Host ("  Failed:          {0}" -f $failed.Count) -ForegroundColor Red
    Write-Host "  ----------------" -ForegroundColor DarkGray

    Write-Host "`n  Press any key to return to menu..." -ForegroundColor Gray
    Pause-ForKey
}

# ---------------------------------------------------------------
#  Interactive menu
# ---------------------------------------------------------------
try {
    $keepRunning = $true
    while ($keepRunning) {
        Show-Banner

        $runningCount = ($Services | ForEach-Object { Get-Service -Name $_.Name -ErrorAction SilentlyContinue } | Where-Object { $_.Status -eq "Running" }).Count
        $stoppedCount = $Services.Count - $runningCount
        Write-Host ("  Services: {0} total | {1} running | {2} stopped" -f $Services.Count, $runningCount, $stoppedCount) -ForegroundColor DarkYellow
        Write-Host ""

        Write-Host "  Select an option:" -ForegroundColor Cyan
        Write-Host "    [1] Stop  all services (disable Defender + performance boost)" -ForegroundColor Yellow
        Write-Host "    [2] Start all services (restore Defender + defaults)"         -ForegroundColor Green
        Write-Host "    [3] Show current service status"                              -ForegroundColor Blue
        Write-Host "    [4] Exit"                                                    -ForegroundColor Gray
        Write-Host ""

        $choice = Read-Host "  Choose (1-4)"

        switch ($choice) {
            "1" { Stop-DefenderServices }
            "2" { Start-DefenderServices }
            "3" {
                Show-Banner
                Show-CurrentStatus
                Pause-ForKey
            }
            "4" {
                Write-Host "`n  Goodbye! Remember to re-enable Defender when done." -ForegroundColor Cyan
                $keepRunning = $false
            }
            default {
                Write-Host "`n  Invalid selection. Please choose 1-4." -ForegroundColor Red
                Pause-ForKey
            }
        }
    }
}
catch {
    Write-Host "`n  Unexpected error: $($_.Exception.Message)" -ForegroundColor Red
}
finally {
    Write-Host "`n"
    Pause-ForKey
}

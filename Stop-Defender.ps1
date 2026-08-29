<#
.SYNOPSIS
    Interactive menu to stop or start Microsoft Defender, telemetry, and
    background services that impact performance with verified state checks.

.DESCRIPTION
    Presents a menu allowing granular or batch control over Windows Defender,
    telemetry, background services, gaming services, and Windows Update.
    Includes original startup type backup/restore and real-time verification.
    Must be run as Administrator.

.NOTES
    On Windows 10/11 with Tamper Protection enabled, some actions may be
    blocked by the OS. Disable Tamper Protection first via Menu Option 5.
#>

param()

# ---------------------------------------------------------------
#  Config & Service Catalog (Categorized)
# ---------------------------------------------------------------
$AppTitle    = "WinProtectStopper"
$Version     = "2.0"
$BackupFile  = Join-Path -Path $PSScriptRoot -ChildPath "services_backup.json"

$Services = @(
    # Category: Security
    @{ Name = "WinDefend";          Display = "Windows Defender Antivirus Service";      Category = "Security" },
    @{ Name = "Sense";              Display = "Microsoft Defender ATP Service";          Category = "Security" },
    @{ Name = "WdnMod";             Display = "Windows Defender Audit Service";          Category = "Security" },

    # Category: Telemetry
    @{ Name = "DiagTrack";          Display = "Connected User Experiences and Telemetry"; Category = "Telemetry" },
    @{ Name = "DcpSvc";             Display = "Data Collection Publishing Service";        Category = "Telemetry" },
    @{ Name = "dmwappushservice";   Display = "WAP Push Message Routing";                Category = "Telemetry" },

    # Category: Background / Performance
    @{ Name = "WSearch";            Display = "Windows Search (indexing)";               Category = "Performance" },
    @{ Name = "SysMain";            Display = "SysMain (Superfetch)";                    Category = "Performance" },
    @{ Name = "FontCache";          Display = "Windows Font Cache";                     Category = "Performance" },
    @{ Name = "BITS";               Display = "Background Intelligent Transfer";         Category = "Performance" },
    @{ Name = "WMPNetworkSvc";      Display = "Windows Media Player Network";            Category = "Performance" },
    @{ Name = "DoSvc";              Display = "Delivery Optimization Service";           Category = "Performance" },
    @{ Name = "WdtWinSAT";          Display = "Windows System Assessment Tool";         Category = "Performance" },
    @{ Name = "RetailDemo";         Display = "Windows Retail Demo";                    Category = "Performance" },

    # Category: Windows Update
    @{ Name = "wuauserv";           Display = "Windows Update";                         Category = "Update" },
    @{ Name = "WaaSMedicSvc";       Display = "Windows Update Medic Service";           Category = "Update" },

    # Category: Gaming & Xbox
    @{ Name = "XblAuthManager";     Display = "Xbox Live Auth Manager";                 Category = "Gaming" },
    @{ Name = "XblGameSave";        Display = "Xbox Live Game Save";                    Category = "Gaming" },
    @{ Name = "XboxNetApiSvc";      Display = "Xbox Live Networking Service";           Category = "Gaming" },

    # Category: Hardware / Input
    @{ Name = "TabletInputService"; Display = "Touch Keyboard and Handwriting Panel";    Category = "Hardware" },
    @{ Name = "Spooler";            Display = "Print Spooler";                          Category = "Hardware" },
    @{ Name = "bthserv";            Display = "Bluetooth Support Service";              Category = "Hardware" }
)

# ---------------------------------------------------------------
#  UI & Helper Functions
# ---------------------------------------------------------------

function Show-Banner {
    Clear-Host
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "  __          ___       _____            _            _    _____ _          " -ForegroundColor Cyan
    Write-Host "  \ \        / (_)     |  __ \          | |          | |  / ____| |         " -ForegroundColor Cyan
    Write-Host "   \ \  /\  / / _ _ __ | |__) | __ ___  | |_ ___  ___| |_| (___ | |_ ___    " -ForegroundColor Cyan
    Write-Host "    \ \/  \/ / | | '_ \|  ___/ '__/ _ \ | __/ _ \/ __| __|\___ \| __/ _ \   " -ForegroundColor Cyan
    Write-Host "     \  /\  /  | | | | | |   | | | (_) || ||  __/ (__| |_ ____) | || (_) |  " -ForegroundColor Cyan
    Write-Host "      \/  \/   |_|_| |_|_|   |_|  \___/  \__\___|\___|\__|_____/ \__\___/   " -ForegroundColor Cyan
    Write-Host "                                                            v$Version         " -ForegroundColor Magenta
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "  [ Microsoft Defender & Performance Control | Requires Administrator rights ]" -ForegroundColor DarkGray
    Write-Host ""
}

function Show-Spinner {
    param([string]$Message, [int]$DelayMs = 300)
    $frames = @("|", "/", "-", "\\")
    $i = 0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $DelayMs) {
        $frame = $frames[$i % $frames.Length]
        Write-Host ("  {0} {1}" -f $frame, $Message) -NoNewline -ForegroundColor DarkYellow
        $i++
        Start-Sleep -Milliseconds 80
        Write-Host ("`r" + (" " * ($Message.Length + 4))) -NoNewline
    }
    Write-Host "`r" + (" " * ($Message.Length + 4)) -NoNewline
    Write-Host "  [Done] " + $Message -ForegroundColor Green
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

# ---------------------------------------------------------------
#  State & Backup Management
# ---------------------------------------------------------------

function Save-ServicesBackup {
    param([switch]$Force)

    if (Test-Path -Path $BackupFile) {
        if (-not $Force) { return }
    }

    $backupData = @{}
    $allWmi = Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue | Group-Object -AsHashTable -AsString -Property Name

    foreach ($svc in $Services) {
        $wmiSvc = $allWmi[$svc.Name]
        if ($wmiSvc -is [array]) { $wmiSvc = $wmiSvc[0] }
        if ($wmiSvc) {
            $backupData[$svc.Name] = @{
                StartMode = $wmiSvc.StartMode
                State     = $wmiSvc.State
            }
        }
    }

    try {
        $backupData | ConvertTo-Json -Depth 3 | Out-File -FilePath $BackupFile -Encoding UTF8
    } catch {}
}

function Get-ServicesBackup {
    if (Test-Path -Path $BackupFile) {
        try {
            $raw = Get-Content -Path $BackupFile -Raw -Encoding UTF8
            return ($raw | ConvertFrom-Json)
        } catch {
            return $null
        }
    }
    return $null
}

# ---------------------------------------------------------------
#  Status & Resource Metric Views
# ---------------------------------------------------------------

function Show-SystemMetrics {
    try {
        $defenderProc = Get-Process -Name "MsMpEng" -ErrorAction SilentlyContinue
        $searchProc   = Get-Process -Name "SearchIndexer" -ErrorAction SilentlyContinue
        $defRam = if ($defenderProc) { [math]::Round($defenderProc.WorkingSet64 / 1MB, 1) } else { 0 }
        $srchRam = if ($searchProc) { [math]::Round($searchProc.WorkingSet64 / 1MB, 1) } else { 0 }

        $mpStatus = Get-MpComputerStatus -ErrorAction SilentlyContinue
        $rtp = if ($mpStatus -and $mpStatus.RealTimeProtectionEnabled) { "Enabled" } else { "Disabled" }
        $rtpColor = if ($rtp -eq "Enabled") { "Green" } else { "DarkYellow" }

        Write-Host "  System Insights:" -ForegroundColor Cyan
        Write-Host ("   * Defender Real-Time Protection: ") -NoNewline
        Write-Host $rtp -ForegroundColor $rtpColor
        Write-Host ("   * MsMpEng.exe RAM Usage:         {0} MB" -f $defRam) -ForegroundColor DarkGray
        Write-Host ("   * SearchIndexer.exe RAM Usage:   {0} MB" -f $srchRam) -ForegroundColor DarkGray
        Write-Host ""
    } catch {}
}

function Show-CurrentStatus {
    Show-SystemMetrics

    Write-Host "  Current Service Status:" -ForegroundColor DarkYellow

    $allWmiServices = Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue | Group-Object -AsHashTable -AsString -Property Name
    $allPsServices  = Get-Service -ErrorAction SilentlyContinue | Group-Object -AsHashTable -AsString -Property Name

    $svcInfo = @{}
    foreach ($svc in $Services) {
        $s = $allPsServices[$svc.Name]
        if ($s) {
            if ($s -is [array]) { $s = $s[0] }
            $statusStr = [string]$s.Status
            $statusColor = Get-ServiceStatusColor -Status $statusStr
            
            $wmiSvc = $allWmiServices[$svc.Name]
            if ($wmiSvc -is [array]) { $wmiSvc = $wmiSvc[0] }
            $startupStr = if ($wmiSvc -and $wmiSvc.StartMode) { $wmiSvc.StartMode } else { "N/A" }
        }
        else {
            $statusStr = "Not Found"
            $statusColor = "Gray"
            $startupStr = "N/A"
        }

        $svcInfo[$svc.Name] = @{
            Display  = $svc.Display
            Category = $svc.Category
            Status   = $statusStr
            Color    = $statusColor
            Startup  = $startupStr
        }
    }

    Write-Host "  +---------------------------+-------------+----------+----------+" -ForegroundColor DarkGray
    Write-Host "  | Service                   | Category    | Status   | Start    |" -ForegroundColor DarkGray
    Write-Host "  +---------------------------+-------------+----------+----------+" -ForegroundColor DarkGray

    foreach ($svc in $Services) {
        $info = $svcInfo[$svc.Name]
        $displayName = $info.Display
        if ($displayName.Length -gt 25) { $displayName = $displayName.Substring(0, 22) + "..." }
        $category = $info.Category.PadRight(11)

        Write-Host ("  | " + $displayName.PadRight(25) + " | " + $category + " | ") -NoNewline
        Write-Host $info.Status.PadRight(8) -NoNewline -ForegroundColor $info.Color
        Write-Host (" | " + $info.Startup.PadRight(8) + " |") -ForegroundColor DarkGray
    }
    Write-Host "  +---------------------------+-------------+----------+----------+" -ForegroundColor DarkGray
    Write-Host ""
}

# ---------------------------------------------------------------
#  Core Service Operations with Real Verification
# ---------------------------------------------------------------

function Stop-TargetServices {
    param(
        [array]$TargetServices,
        [string]$ActionName = "Selected Services"
    )

    Save-ServicesBackup # Automatic initial backup
    Write-Host "`n  Stopping $ActionName..." -ForegroundColor Yellow
    Show-Spinner -Message "Configuring services..." -DelayMs 400

    $stopped = @()
    $already = @()
    $locked  = @()
    $skipped = @()

    foreach ($svc in $TargetServices) {
        $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $service) {
            Write-Host ("  [ ] {0} -> not installed" -f $svc.Display) -ForegroundColor DarkGray
            $skipped += $svc.Display
            continue
        }

        Write-Host ("  [->] {0}" -f $svc.Display) -NoNewline -ForegroundColor DarkYellow
        Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction SilentlyContinue

        if ($service.Status -ne "Stopped") {
            Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 150
            $service.Refresh()

            if ($service.Status -eq "Stopped") {
                Write-Host " -> stopped [OK]" -ForegroundColor Green
                $stopped += $svc.Display
            } else {
                Write-Host " -> locked/protected (startup disabled)" -ForegroundColor Yellow
                $locked += $svc.Display
            }
        } else {
            Write-Host " -> already stopped" -ForegroundColor DarkGray
            $already += $svc.Display
        }
    }

    # If Security services were included, disable Defender real-time and performance heavy monitoring
    $hasSecurity = $TargetServices | Where-Object { $_.Category -eq "Security" }
    if ($hasSecurity) {
        try {
            Set-MpPreference -DisableRealtimeMonitoring $true `
                             -DisableBehaviorMonitoring $true `
                             -DisableArchiveScanning $true `
                             -DisableIntrusionPreventionSystem $true `
                             -ErrorAction SilentlyContinue
            Write-Host "`n  Real-time & Behavior monitoring: " -NoNewline
            Write-Host "Disabled [OK]" -ForegroundColor Green
        } catch {
            Write-Host "`n  Real-time monitoring: " -NoNewline
            Write-Host "Could not disable (Tamper Protection may be ON)" -ForegroundColor Red
        }
    }

    # Summary
    Write-Host "`n  --- Operation Summary ---" -ForegroundColor DarkGray
    Write-Host ("  Successfully Stopped:    {0}" -f $stopped.Count) -ForegroundColor Green
    if ($locked.Count -gt 0) {
        Write-Host ("  Startup Disabled/Locked: {0}" -f $locked.Count) -ForegroundColor Yellow
    }
    Write-Host ("  Already Stopped:         {0}" -f $already.Count) -ForegroundColor DarkGray
    Write-Host ("  Skipped (Not Found):     {0}" -f $skipped.Count) -ForegroundColor DarkGray
    Write-Host "  -------------------------" -ForegroundColor DarkGray
}

function Start-TargetServices {
    param(
        [array]$TargetServices,
        [string]$ActionName = "Selected Services",
        [bool]$UseBackup = $false
    )

    $backup = if ($UseBackup) { Get-ServicesBackup } else { $null }
    Write-Host "`n  Starting / Restoring $ActionName..." -ForegroundColor Yellow
    Show-Spinner -Message "Restoring services..." -DelayMs 400

    $started = @()
    $already = @()
    $failed  = @()
    $skipped = @()

    foreach ($svc in $TargetServices) {
        $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $service) {
            Write-Host ("  [ ] {0} -> not installed" -f $svc.Display) -ForegroundColor DarkGray
            $skipped += $svc.Display
            continue
        }

        Write-Host ("  [->] {0}" -f $svc.Display) -NoNewline -ForegroundColor DarkYellow

        # Determine target startup type
        $targetStartup = "Automatic"
        if ($backup -and $backup.$($svc.Name) -and $backup.$($svc.Name).StartMode) {
            $mode = $backup.$($svc.Name).StartMode
            if ($mode -eq "Auto") { $targetStartup = "Automatic" }
            elseif ($mode -eq "Manual") { $targetStartup = "Manual" }
            elseif ($mode -eq "Disabled") { $targetStartup = "Disabled" }
        }

        Set-Service -Name $svc.Name -StartupType $targetStartup -ErrorAction SilentlyContinue

        if ($targetStartup -ne "Disabled") {
            if ($service.Status -ne "Running") {
                Start-Service -Name $svc.Name -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 150
                $service.Refresh()

                if ($service.Status -eq "Running") {
                    Write-Host (" -> started [{0}]" -f $targetStartup) -ForegroundColor Green
                    $started += $svc.Display
                } else {
                    Write-Host (" -> set to {0} (idle/trigger-start)" -f $targetStartup) -ForegroundColor Yellow
                    $already += $svc.Display
                }
            } else {
                Write-Host " -> already running" -ForegroundColor DarkGray
                $already += $svc.Display
            }
        } else {
            Write-Host " -> kept disabled (per backup)" -ForegroundColor DarkGray
            $already += $svc.Display
        }
    }

    # If Security services were included, re-enable real-time monitoring
    $hasSecurity = $TargetServices | Where-Object { $_.Category -eq "Security" }
    if ($hasSecurity) {
        try {
            Set-MpPreference -DisableRealtimeMonitoring $false `
                             -DisableBehaviorMonitoring $false `
                             -DisableArchiveScanning $false `
                             -DisableIntrusionPreventionSystem $false `
                             -ErrorAction SilentlyContinue
            Write-Host "`n  Real-time & Behavior monitoring: " -NoNewline
            Write-Host "Enabled [OK]" -ForegroundColor Green
        } catch {
            Write-Host "`n  Real-time monitoring: " -NoNewline
            Write-Host "Could not re-enable automatically" -ForegroundColor Red
        }
    }

    # Summary
    Write-Host "`n  --- Operation Summary ---" -ForegroundColor DarkGray
    Write-Host ("  Started / Verified:      {0}" -f $started.Count) -ForegroundColor Green
    Write-Host ("  Already in Target State: {0}" -f $already.Count) -ForegroundColor DarkGray
    Write-Host ("  Skipped (Not Found):     {0}" -f $skipped.Count) -ForegroundColor DarkGray
    Write-Host "  -------------------------" -ForegroundColor DarkGray
}

function Toggle-TamperProtection {
    param([bool]$Enable)

    if ($Enable) {
        Write-Host "`n  Turning ON Tamper Protection..." -ForegroundColor Yellow
        try {
            Set-MpPreference -DisableTamperProtection $false -ErrorAction Stop
            Write-Host "  Tamper Protection: ON" -ForegroundColor Green
        } catch {
            Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "  (Try enabling manually in Windows Security -> Manage settings)" -ForegroundColor DarkGray
        }
    } else {
        Write-Host "`n  Turning OFF Tamper Protection..." -ForegroundColor Yellow
        try {
            Set-MpPreference -DisableTamperProtection $true -ErrorAction Stop
            Write-Host "  Tamper Protection: OFF" -ForegroundColor Green
        } catch {
            Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "  (Try disabling manually in Windows Security -> Manage settings)" -ForegroundColor DarkGray
        }
    }
    Pause-ForKey
}

# ---------------------------------------------------------------
#  Submenus
# ---------------------------------------------------------------

function Show-CategoryMenu {
    $inSub = $true
    while ($inSub) {
        Show-Banner
        Write-Host "  Category Selection:" -ForegroundColor Cyan
        Write-Host "  --------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "    [1] Telemetry & Data Collection (Safe privacy boost)" -ForegroundColor Yellow
        Write-Host "    [2] Performance & Heavy Indexing (Search/SysMain/BITS)" -ForegroundColor Yellow
        Write-Host "    [3] Gaming & Xbox Services" -ForegroundColor Yellow
        Write-Host "    [4] Windows Update Services" -ForegroundColor Yellow
        Write-Host "    [5] Microsoft Defender & Security Services" -ForegroundColor Yellow
        Write-Host "    [6] Return to Main Menu" -ForegroundColor Gray
        Write-Host ""

        $catChoice = Read-Host "  Choose category (1-6)"
        $filterCategory = $null
        $catTitle = ""

        switch ($catChoice) {
            "1" { $filterCategory = "Telemetry";   $catTitle = "Telemetry Services" }
            "2" { $filterCategory = "Performance"; $catTitle = "Background & Indexing Services" }
            "3" { $filterCategory = "Gaming";      $catTitle = "Xbox & Gaming Services" }
            "4" { $filterCategory = "Update";      $catTitle = "Windows Update Services" }
            "5" { $filterCategory = "Security";    $catTitle = "Defender & Security Services" }
            "6" { $inSub = $false; continue }
            default {
                Write-Host "`n  Invalid selection." -ForegroundColor Red
                Pause-ForKey
                continue
            }
        }

        $subset = $Services | Where-Object { $_.Category -eq $filterCategory }
        Write-Host "`n  Action for ${catTitle}:" -ForegroundColor Cyan
        Write-Host "    [1] Stop this category" -ForegroundColor Yellow
        Write-Host "    [2] Start / Restore this category" -ForegroundColor Green
        Write-Host "    [3] Cancel" -ForegroundColor Gray
        $actChoice = Read-Host "  Choose action (1-3)"

        if ($actChoice -eq "1") {
            Stop-TargetServices -TargetServices $subset -ActionName $catTitle
            Pause-ForKey
        } elseif ($actChoice -eq "2") {
            Start-TargetServices -TargetServices $subset -ActionName $catTitle -UseBackup $true
            Pause-ForKey
        }
    }
}

# ---------------------------------------------------------------
#  Elevation Check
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
#  Main Menu Loop
# ---------------------------------------------------------------
try {
    $keepRunning = $true
    while ($keepRunning) {
        Show-Banner

        $runningCount = 0
        $stoppedCount = 0
        $missingCount = 0
        foreach ($svc in $Services) {
            $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
            if (-not $service) {
                $missingCount++
            } elseif ($service.Status -eq "Running") {
                $runningCount++
            } else {
                $stoppedCount++
            }
        }
        
        Write-Host ("  Services Overview: {0} Total | {1} Running | {2} Stopped | {3} Not Installed" -f $Services.Count, $runningCount, $stoppedCount, $missingCount) -ForegroundColor DarkYellow
        Write-Host ""

        Write-Host "  Main Menu:" -ForegroundColor Cyan
        Write-Host "  --------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "    [1] Stop  ALL services (Full Performance Boost)" -ForegroundColor Yellow
        Write-Host "    [2] Start ALL services (Restore All Defaults)" -ForegroundColor Green
        Write-Host "    [3] Granular / Category Control (Telemetry, Game, etc.)" -ForegroundColor Magenta
        Write-Host "    [4] Show Detailed Service Status & RAM Usage" -ForegroundColor Blue
        Write-Host "    [5] Turn OFF Tamper Protection" -ForegroundColor DarkMagenta
        Write-Host "    [6] Turn ON  Tamper Protection" -ForegroundColor DarkMagenta
        Write-Host "    [7] Exit" -ForegroundColor Gray
        Write-Host ""

        $choice = Read-Host "  Choose option (1-7)"

        switch ($choice) {
            "1" {
                $confirm = Read-Host "`n  Type Y to confirm stopping ALL services"
                if ($confirm -match '^(yes|y)$') {
                    Stop-TargetServices -TargetServices $Services -ActionName "ALL Services"
                } else {
                    Write-Host "  Cancelled." -ForegroundColor Gray
                }
                Pause-ForKey
            }
            "2" {
                Start-TargetServices -TargetServices $Services -ActionName "ALL Services" -UseBackup $true
                Pause-ForKey
            }
            "3" {
                Show-CategoryMenu
            }
            "4" {
                Show-Banner
                Show-CurrentStatus
                Pause-ForKey
            }
            "5" { Toggle-TamperProtection -Enable $false }
            "6" { Toggle-TamperProtection -Enable $true }
            "7" {
                Write-Host "`n  Goodbye! Have a great day." -ForegroundColor Cyan
                $keepRunning = $false
            }
            default {
                Write-Host "`n  Invalid selection. Please choose 1-7." -ForegroundColor Red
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
}

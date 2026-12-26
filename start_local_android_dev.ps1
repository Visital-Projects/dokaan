<#
.SYNOPSIS
    Starts and verifies the local Dokaan Docker environment and configures
    ADB reverse forwarding for connected Android devices.

.DESCRIPTION
    - Starts existing admin and web Docker Compose projects only if needed
      (never rebuilds images, never recreates volumes, never touches production).
    - Verifies all five Dokaan containers (dokaan_app, dokaan_web, dokaan_db,
      dokaan_phpmyadmin, dokaan_storefront).
    - Verifies Firebase safety flags inside dokaan_app without enabling push
      notifications or exposing token values.
    - Verifies local Laravel API (http://localhost:8090/api/settings) and
      Next.js storefront (http://localhost:3000).
    - Detects connected Android devices, handles disconnected/unauthorized
      states gracefully, and ensures `adb reverse tcp:8090 tcp:8090`.
    - With -Watch, continuously monitors USB device connections and restores
      ADB reverse automatically after reconnection. Exit cleanly with Ctrl+C.

.EXAMPLE
    .\start_local_android_dev.ps1

.EXAMPLE
    .\start_local_android_dev.ps1 -Watch

.EXAMPLE
    .\start_local_android_dev.ps1 -Watch -PollSeconds 2
#>

[CmdletBinding()]
param(
    [switch]$Watch,
    [ValidateRange(1, 60)]
    [int]$PollSeconds = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# --- Configuration ---
$ProjectRoot       = $PSScriptRoot
$AdminComposeFile  = Join-Path $ProjectRoot "admin\docker-compose.yml"
$WebComposeFile    = Join-Path $ProjectRoot "web\docker-compose.yml"

$AdminContainers   = @("dokaan_db", "dokaan_app", "dokaan_web", "dokaan_phpmyadmin")
$WebContainers     = @("dokaan_storefront")
$AllContainers     = $AdminContainers + $WebContainers

$LaravelApiUrl     = "http://localhost:8090/api/settings"
$StorefrontUrl     = "http://localhost:3000"
$ReversePort       = 8090

# --- Output helpers ---
function Write-Section {
    param([string]$Title)
    Write-Host ""
    Write-Host "=== $Title ===" -ForegroundColor Cyan
}

function Write-Ok {
    param([string]$Message)
    Write-Host "[OK]   $Message" -ForegroundColor Green
}

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Cyan
}

function Write-Warn {
    param([string]$Message)
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
}

function Write-Err {
    param([string]$Message)
    Write-Host "[FAIL] $Message" -ForegroundColor Red
}

function Get-Timestamp {
    return (Get-Date).ToString("HH:mm:ss")
}

# --- Tool discovery ---
function Resolve-AdbPath {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $candidates = @()
    if ($env:ANDROID_HOME) {
        $candidates += (Join-Path $env:ANDROID_HOME "platform-tools\adb.exe")
    }
    if ($env:ANDROID_SDK_ROOT) {
        $candidates += (Join-Path $env:ANDROID_SDK_ROOT "platform-tools\adb.exe")
    }
    $candidates += "D:\Android\Sdk\platform-tools\adb.exe"
    if ($env:LOCALAPPDATA) {
        $candidates += (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe")
    }

    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }

    return $null
}

# --- Docker helpers ---
function Get-ContainerStatus {
    param([string]$Name)
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = & docker inspect --format "{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}" $Name 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($output)) {
            return [PSCustomObject]@{ Name = $Name; State = "missing"; Health = "none" }
        }
        $parts = ($output | Select-Object -First 1).Trim().Split("|")
        $state = if ($parts.Length -ge 1) { $parts[0] } else { "unknown" }
        $health = if ($parts.Length -ge 2) { $parts[1] } else { "none" }
        return [PSCustomObject]@{ Name = $Name; State = $state; Health = $health }
    }
    finally {
        $ErrorActionPreference = $oldEap
    }
}

function Start-ComposeStackIfNeeded {
    param(
        [string]$Label,
        [string]$ComposeFile,
        [string[]]$ContainerNames
    )

    if (-not (Test-Path -LiteralPath $ComposeFile)) {
        Write-Err "$Label compose file not found: $ComposeFile"
        return $false
    }

    $needsStart = $false
    foreach ($name in $ContainerNames) {
        $status = Get-ContainerStatus -Name $name
        if ($status.State -ne "running") {
            $needsStart = $true
            break
        }
    }

    if (-not $needsStart) {
        Write-Ok "$Label stack already running (skipping docker compose up)."
        return $true
    }

    Write-Info "Starting $Label Docker Compose stack..."
    $composeDir = Split-Path -Parent $ComposeFile
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & docker compose --project-directory $composeDir -f $ComposeFile up -d
        if ($LASTEXITCODE -ne 0) {
            Write-Err "Failed to start $Label stack (exit code $LASTEXITCODE)."
            return $false
        }
        Write-Ok "$Label stack started."
        return $true
    }
    finally {
        $ErrorActionPreference = $oldEap
    }
}

function Test-AllContainers {
    param([int]$MaxWaitSeconds = 30)

    $deadline = (Get-Date).AddSeconds($MaxWaitSeconds)
    $allReady = $false

    while ($true) {
        $statuses = @()
        $pending = $false

        foreach ($name in $AllContainers) {
            $s = Get-ContainerStatus -Name $name
            $statuses += $s
            if ($s.State -ne "running") {
                $pending = $true
            }
            elseif ($s.Health -eq "starting") {
                $pending = $true
            }
        }

        if (-not $pending) {
            $allReady = $true
            break
        }

        if ((Get-Date) -ge $deadline) {
            break
        }

        Start-Sleep -Seconds 2
    }

    $allOk = $true
    foreach ($s in $statuses) {
        if ($s.State -eq "running" -and ($s.Health -eq "healthy" -or $s.Health -eq "none")) {
            $healthLabel = if ($s.Health -eq "healthy") { " (healthy)" } else { "" }
            Write-Ok ("{0,-18} : {1}{2}" -f $s.Name, $s.State, $healthLabel)
        }
        else {
            Write-Err ("{0,-18} : {1} (health: {2})" -f $s.Name, $s.State, $s.Health)
            $allOk = $false
        }
    }

    return ($allReady -and $allOk)
}

# --- Firebase safety check (read-only, never prints raw tokens) ---
function Test-FirebaseSafetyFlags {
    $appStatus = Get-ContainerStatus -Name "dokaan_app"
    if ($appStatus.State -ne "running") {
        Write-Err "Cannot check Firebase safety flags: dokaan_app is not running."
        return $false
    }

    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $lines = & docker inspect --format "{{range .Config.Env}}{{println .}}{{end}}" dokaan_app 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $lines) {
            Write-Err "Failed to read safety flags from dokaan_app."
            return $false
        }
    }
    finally {
        $ErrorActionPreference = $oldEap
    }

    $map = @{}
    foreach ($line in $lines) {
        if ($line -match "^(FIREBASE_PUSH_ENABLED|FIREBASE_LOCAL_ALLOWLIST_ONLY|FIREBASE_TEST_DEVICE_TOKENS|MAIL_MAILER)=(.*)$") {
            $key = $matches[1].Trim()
            $val = $matches[2].Trim()
            if ($key -eq "FIREBASE_TEST_DEVICE_TOKENS") {
                if ([string]::IsNullOrWhiteSpace($val)) {
                    $map[$key] = "EMPTY"
                }
                else {
                    $count = @($val.Split(",") | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count
                    $map[$key] = "SET($count)"
                }
            }
            else {
                $map[$key] = $val
            }
        }
    }

    foreach ($k in @("FIREBASE_PUSH_ENABLED", "FIREBASE_LOCAL_ALLOWLIST_ONLY", "FIREBASE_TEST_DEVICE_TOKENS", "MAIL_MAILER")) {
        if (-not $map.ContainsKey($k)) {
            $map[$k] = "<unset>"
        }
    }

    $allSafe = $true

    if ($map["FIREBASE_PUSH_ENABLED"] -eq "false") {
        Write-Ok "FIREBASE_PUSH_ENABLED=false"
    }
    else {
        Write-Err "FIREBASE_PUSH_ENABLED=$($map['FIREBASE_PUSH_ENABLED']) (expected: false)"
        $allSafe = $false
    }

    if ($map["FIREBASE_LOCAL_ALLOWLIST_ONLY"] -eq "true") {
        Write-Ok "FIREBASE_LOCAL_ALLOWLIST_ONLY=true"
    }
    else {
        Write-Warn "FIREBASE_LOCAL_ALLOWLIST_ONLY=$($map['FIREBASE_LOCAL_ALLOWLIST_ONLY']) (expected: true)"
        $allSafe = $false
    }

    if ($map["FIREBASE_TEST_DEVICE_TOKENS"] -eq "EMPTY") {
        Write-Ok "FIREBASE_TEST_DEVICE_TOKENS=EMPTY"
    }
    else {
        Write-Warn "FIREBASE_TEST_DEVICE_TOKENS=$($map['FIREBASE_TEST_DEVICE_TOKENS']) (allowlist non-empty; raw values hidden)"
    }

    if ($map["MAIL_MAILER"] -eq "log") {
        Write-Ok "MAIL_MAILER=log"
    }
    else {
        Write-Warn "MAIL_MAILER=$($map['MAIL_MAILER']) (expected: log)"
    }

    return $allSafe
}

# --- HTTP health check ---
function Test-HttpEndpoint {
    param(
        [string]$Label,
        [string]$Url,
        [int]$TimeoutSeconds = 5,
        [int]$MaxAttempts = 5
    )

    for ($i = 1; $i -le $MaxAttempts; $i++) {
        try {
            $resp = Invoke-WebRequest -Uri $Url -Method Get -UseBasicParsing -TimeoutSec $TimeoutSeconds -ErrorAction Stop
            $code = [int]$resp.StatusCode
            if ($code -ge 200 -and $code -lt 400) {
                Write-Ok "$Label reachable -> HTTP $code ($Url)"
                return $true
            }
            Write-Warn "$Label returned HTTP $code ($Url)"
            return $false
        }
        catch {
            if ($i -lt $MaxAttempts) {
                Start-Sleep -Seconds 2
            }
            else {
                $errMsg = $_.Exception.Message
                Write-Err "$Label unreachable ($Url): $errMsg"
                return $false
            }
        }
    }

    return $false
}

# --- ADB helpers ---
function Get-AdbDevices {
    param([string]$AdbPath)

    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $raw = & $AdbPath devices -l 2>$null
        if ($LASTEXITCODE -ne 0) {
            return @()
        }
    }
    finally {
        $ErrorActionPreference = $oldEap
    }

    $devices = @()
    foreach ($line in $raw) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
        if ($trimmed -like "List of devices attached*") { continue }
        if ($trimmed -like "*daemon not running*" -or $trimmed -like "*daemon started successfully*") { continue }

        $tokens = $trimmed -split "\s+"
        if ($tokens.Length -ge 2) {
            $serial = $tokens[0]
            $state = $tokens[1]
            $model = ""
            foreach ($tok in $tokens) {
                if ($tok -like "model:*") {
                    $model = $tok.Substring(6)
                    break
                }
            }
            $devices += [PSCustomObject]@{
                Serial = $serial
                State  = $state
                Model  = $model
            }
        }
    }

    return ,$devices
}

function Test-AdbReverse {
    param(
        [string]$AdbPath,
        [string]$Serial,
        [int]$Port
    )

    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $list = & $AdbPath -s $Serial reverse --list 2>$null
        if ($LASTEXITCODE -ne 0) {
            return $false
        }
        $target = "tcp:$Port tcp:$Port"
        foreach ($line in $list) {
            if ($line -match [regex]::Escape($target)) {
                return $true
            }
        }
        return $false
    }
    finally {
        $ErrorActionPreference = $oldEap
    }
}

function Ensure-AdbReverse {
    param(
        [string]$AdbPath,
        [string]$Serial,
        [int]$Port
    )

    if (Test-AdbReverse -AdbPath $AdbPath -Serial $Serial -Port $Port) {
        return [PSCustomObject]@{ Success = $true; Action = "already_active" }
    }

    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & $AdbPath -s $Serial reverse "tcp:$Port" "tcp:$Port" 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0 -and (Test-AdbReverse -AdbPath $AdbPath -Serial $Serial -Port $Port)) {
            return [PSCustomObject]@{ Success = $true; Action = "configured" }
        }
        return [PSCustomObject]@{ Success = $false; Action = "failed" }
    }
    finally {
        $ErrorActionPreference = $oldEap
    }
}

function Sync-AndroidDevices {
    param(
        [string]$AdbPath,
        [int]$Port,
        [switch]$QuietWhenUnchanged,
        [hashtable]$PreviousStates = @{}
    )

    $devices = Get-AdbDevices -AdbPath $AdbPath
    $currentStates = @{}
    $authorizedCount = 0
    $reverseOkCount = 0

    if ($devices.Count -eq 0) {
        $currentStates["__none__"] = "disconnected"
        if (-not $QuietWhenUnchanged -or -not $PreviousStates.ContainsKey("__none__")) {
            $prefix = if ($QuietWhenUnchanged) { "[$(Get-Timestamp)] " } else { "" }
            Write-Warn "${prefix}No Android device connected. Connect via USB with USB Debugging enabled."
        }
        return [PSCustomObject]@{
            States          = $currentStates
            AuthorizedCount = 0
            ReverseOkCount  = 0
            TotalCount      = 0
        }
    }

    foreach ($dev in $devices) {
        $label = if ($dev.Model) { "$($dev.Serial) ($($dev.Model))" } else { $dev.Serial }
        $prev = if ($PreviousStates.ContainsKey($dev.Serial)) { $PreviousStates[$dev.Serial] } else { $null }
        $prefix = if ($QuietWhenUnchanged) { "[$(Get-Timestamp)] " } else { "" }

        if ($dev.State -eq "device") {
            $authorizedCount++
            $rev = Ensure-AdbReverse -AdbPath $AdbPath -Serial $dev.Serial -Port $Port
            $stateKey = if ($rev.Success) { "device:reverse_ok" } else { "device:reverse_fail" }
            $currentStates[$dev.Serial] = $stateKey

            if ($rev.Success) {
                $reverseOkCount++
                if ($rev.Action -eq "configured") {
                    if ($prev -and $prev -ne $stateKey) {
                        Write-Ok "${prefix}Device $label reconnected -> adb reverse tcp:$Port tcp:$Port restored."
                    }
                    else {
                        Write-Ok "${prefix}Device $label authorized -> adb reverse tcp:$Port tcp:$Port configured."
                    }
                }
                elseif (-not $QuietWhenUnchanged -or $prev -ne $stateKey) {
                    Write-Ok "${prefix}Device $label authorized -> adb reverse tcp:$Port tcp:$Port active."
                }
            }
            else {
                if (-not $QuietWhenUnchanged -or $prev -ne $stateKey) {
                    Write-Err "${prefix}Device $label authorized -> FAILED to set adb reverse tcp:$Port tcp:$Port."
                }
            }
        }
        elseif ($dev.State -eq "unauthorized") {
            $currentStates[$dev.Serial] = "unauthorized"
            if (-not $QuietWhenUnchanged -or $prev -ne "unauthorized") {
                Write-Warn "${prefix}Device $label is UNAUTHORIZED. Unlock phone and accept the 'Allow USB debugging' prompt."
            }
        }
        else {
            $currentStates[$dev.Serial] = $dev.State
            if (-not $QuietWhenUnchanged -or $prev -ne $dev.State) {
                Write-Warn "${prefix}Device $label state is '$($dev.State)'. Check USB cable/connection."
            }
        }
    }

    if ($QuietWhenUnchanged) {
        foreach ($oldSerial in $PreviousStates.Keys) {
            if ($oldSerial -eq "__none__") { continue }
            if (-not $currentStates.ContainsKey($oldSerial)) {
                Write-Warn "[$(Get-Timestamp)] Device $oldSerial disconnected."
            }
        }
    }

    return [PSCustomObject]@{
        States          = $currentStates
        AuthorizedCount = $authorizedCount
        ReverseOkCount  = $reverseOkCount
        TotalCount      = $devices.Count
    }
}

# =====================================================================
# Main execution
# =====================================================================

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Magenta
Write-Host "  Dokaan Local Android Dev Environment" -ForegroundColor Magenta
Write-Host "  Mode: $(if ($Watch) { 'WATCH (monitoring USB every ' + $PollSeconds + 's)' } else { 'SINGLE CHECK & SETUP' })" -ForegroundColor Magenta
Write-Host "==========================================================" -ForegroundColor Magenta

# 1. Verify Docker CLI & daemon
Write-Section "1. Docker Engine"
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Err "Docker CLI not found in PATH. Install or start Docker Desktop."
    exit 1
}

$oldEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& docker info *> $null
$dockerReady = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = $oldEap

if (-not $dockerReady) {
    Write-Err "Docker daemon is not running. Start Docker Desktop and re-run this script."
    exit 1
}
Write-Ok "Docker engine is running."

# 2. Start existing Compose stacks only when needed
Write-Section "2. Docker Compose Stacks"
$adminOk = Start-ComposeStackIfNeeded -Label "admin" -ComposeFile $AdminComposeFile -ContainerNames $AdminContainers
$webOk   = if ($adminOk) {
    Start-ComposeStackIfNeeded -Label "web" -ComposeFile $WebComposeFile -ContainerNames $WebContainers
} else {
    $false
}

# 3. Verify all 5 containers
Write-Section "3. Container Health (5 Dokaan Containers)"
$containersOk = Test-AllContainers -MaxWaitSeconds 30

# 4. Verify Firebase safety flags (read-only)
Write-Section "4. Firebase & Mail Safety Flags"
$safetyOk = Test-FirebaseSafetyFlags

# 5. Verify local HTTP endpoints
Write-Section "5. Local Service Endpoints"
$apiOk        = Test-HttpEndpoint -Label "Laravel API      " -Url $LaravelApiUrl -MaxAttempts 6
$storefrontOk = Test-HttpEndpoint -Label "Next.js Storefront" -Url $StorefrontUrl -MaxAttempts 6

# 6. Android device & ADB reverse
Write-Section "6. Android Device & ADB Reverse (tcp:$ReversePort -> tcp:$ReversePort)"
$adbPath = Resolve-AdbPath
if (-not $adbPath) {
    Write-Err "adb executable not found. Install Android Platform-Tools or add it to PATH."
    exit 1
}
Write-Info "Using ADB: $adbPath"

$syncResult = Sync-AndroidDevices -AdbPath $adbPath -Port $ReversePort

# 7. Summary
Write-Section "Summary"
Write-Host "  Admin Panel : http://localhost:8090/admin/login" -ForegroundColor White
Write-Host "  Seller Panel: http://localhost:8090/seller/login" -ForegroundColor White
Write-Host "  Laravel API : http://localhost:8090/api/settings" -ForegroundColor White
Write-Host "  Storefront  : http://localhost:3000" -ForegroundColor White
Write-Host "  phpMyAdmin  : http://localhost:8081" -ForegroundColor White
Write-Host "  MySQL       : localhost:3307" -ForegroundColor White
Write-Host "  Phone API   : http://127.0.0.1:8090 (via ADB reverse)" -ForegroundColor White
Write-Host ""

$envHealthy = ($adminOk -and $webOk -and $containersOk -and $apiOk -and $storefrontOk)
if ($envHealthy -and $safetyOk) {
    Write-Ok "Docker environment, endpoints, and safety flags are READY."
}
elseif (-not $envHealthy) {
    Write-Warn "One or more Docker services/endpoints need attention (see above)."
}
else {
    Write-Warn "Services are up, but one or more safety flags need attention (see above)."
}

# 8. Optional Watch mode
if ($Watch) {
    Write-Section "Watch Mode Active (Press Ctrl+C to exit)"
    Write-Info "Monitoring Android USB connection every ${PollSeconds}s..."
    $prevStates = $syncResult.States
    try {
        while ($true) {
            Start-Sleep -Seconds $PollSeconds
            $res = Sync-AndroidDevices -AdbPath $adbPath -Port $ReversePort -QuietWhenUnchanged -PreviousStates $prevStates
            $prevStates = $res.States
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] {
        # Expected on Ctrl+C in some hosts
    }
    finally {
        Write-Host ""
        Write-Info "Watch mode stopped cleanly. Docker containers were left running."
    }
    exit 0
}

if (-not $envHealthy) {
    exit 1
}

exit 0

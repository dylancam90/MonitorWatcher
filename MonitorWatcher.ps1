# MonitorWatcher - automatically restore Arzopa brightness after connection.
# Compatible with Windows PowerShell 5.1.

# Configuration
$monitorId = "GWD1580"
$utility = "$HOME\Tools\ControlMyMonitor\ControlMyMonitor.exe"
$logPath = "$HOME\Scripts\MonitorWatcher.log"

$brightness = 100
$pollInterval = 2               # Seconds
$initializationDelayMs = 500    # Milliseconds
$retryIntervalMs = 250          # Milliseconds before verification/retry
$maxAttempts = 5

function Write-Log {
    param(
        [string]$message,
        [ValidateSet("INFO", "WARN", "ERROR")]
        [string]$level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $entry = "[$timestamp] [$level] $message"

    Add-Content -LiteralPath $logPath -Value $entry -Encoding UTF8
    Write-Host $entry
}

function Test-MonitorConnected {
    $monitors = Get-CimInstance -Namespace root/WMI `
        -ClassName WmiMonitorID -ErrorAction Stop

    $monitor = $monitors | Where-Object {
        $_.Active -and $_.InstanceName -like "DISPLAY\$monitorId\*"
    }

    return [bool]$monitor
}

function Get-MonitorBrightness {
    $process = Start-Process -FilePath $utility `
        -ArgumentList "/GetValue", $monitorId, "10" `
        -WorkingDirectory (Split-Path -Parent $utility) `
        -Wait -PassThru -ErrorAction Stop

    # ControlMyMonitor returns the VCP value through the process exit code.
    return $process.ExitCode
}

function Set-MonitorBrightness {
    param(
        [ValidateRange(0, 100)]
        [int]$value
    )

    Start-Process -FilePath $utility `
        -ArgumentList "/SetValue", $monitorId, "10", $value `
        -WorkingDirectory (Split-Path -Parent $utility) `
        -Wait -ErrorAction Stop
}

function Restore-MonitorBrightness {
    Start-Sleep -Milliseconds $initializationDelayMs

    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        try {
            Set-MonitorBrightness -Value $brightness
            Start-Sleep -Milliseconds $retryIntervalMs

            $currentBrightness = Get-MonitorBrightness

            if ($currentBrightness -eq $brightness) {
                Write-Log "Brightness verified at $brightness% (attempt $attempt)."
                return
            }

            Write-Log "Brightness verification failed (reported value: $currentBrightness). Attempt $attempt of $maxAttempts." -Level "WARN"
        }
        catch {
            Write-Log "Brightness command failed on attempt ${attempt}: $($_.Exception.Message)" -Level "WARN"
            Start-Sleep -Milliseconds $retryIntervalMs
        }
    }

    Write-Log "Unable to verify brightness after $maxAttempts attempts. Will retry on the next connection." -Level "ERROR"
}

# Main watcher
Write-Log "MonitorWatcher started."

if (-not (Test-Path -LiteralPath $utility -PathType Leaf)) {
    Write-Log "ControlMyMonitor executable not found: $utility" -Level "ERROR"
    exit 1
}

$wasConnected = $false

while ($true) {
    try {
        $isConnected = Test-MonitorConnected

        if ($isConnected -and -not $wasConnected) {
            # Record the state before adjusting brightness so a failed write
            # does not cause the watcher to retry forever on every poll.
            $wasConnected = $true

            Write-Log "Arzopa connected."
            Restore-MonitorBrightness
        }
        elseif (-not $isConnected -and $wasConnected) {
            $wasConnected = $false

            Write-Log "Arzopa disconnected."
        }
    }
    catch {
        # A failed WMI query is not evidence that the monitor disconnected.
        # Keep the previous state and try again on the next poll.
        Write-Log "Watcher error: $($_.Exception.Message)" -Level "ERROR"
    }

    Start-Sleep -Seconds $pollInterval
}

# MonitorWatcher

A Windows PowerShell utility that automatically restores an external monitor's brightness when it connects. Originally built for the Arzopa A1 Gamut USB-C portable monitor.

MonitorWatcher detects displays using WMI, adjusts hardware brightness through DDC/CI, verifies the result, and retries failed adjustments. It runs in the background using Windows Task Scheduler and logs connection events, warnings, and errors.

## Requirements

- Windows 10 or 11 with Windows PowerShell 5.1.
- A monitor that supports DDC/CI brightness control (VCP code `10`).
- [NirSoft ControlMyMonitor](https://www.nirsoft.net/utils/control_my_monitor.html).

ControlMyMonitor is a required runtime dependency and is **not bundled** in this repository. Download the [official ZIP](https://www.nirsoft.net/utils/controlmymonitor.zip) and extract all its files to:

```text
%USERPROFILE%\Tools\ControlMyMonitor\
```

ControlMyMonitor is portable freeware distributed under its own terms.

## Installation

1. Clone or extract this repository into `%USERPROFILE%\Scripts\MonitorWatcher\`.
2. Open native Windows PowerShell (not WSL) and navigate to the project:

   ```powershell
   Set-Location "$HOME\Scripts\MonitorWatcher"
   ```

3. Check the execution policy:

   ```powershell
   Get-ExecutionPolicy -List
   ```

   If scripts are disabled on your personal PC, allow local scripts for your user account:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
   ```

   This setting persists across sessions and does not require administrator privileges. Group Policy may override it. If you downloaded the script, review its source before explicitly unblocking it:

   ```powershell
   Unblock-File .\MonitorWatcher.ps1
   ```

   See [PowerShell execution policies](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies).

4. Identify your monitor:

   ```powershell
   Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorID |
       Select-Object InstanceName, Active
   ```

   Unplug the external monitor and repeat the command. Use the short ID from the entry that disappears (e.g., `GWD1580` from `DISPLAY\GWD1580\`). In ControlMyMonitor, **Ctrl+M** also copies monitor identifiers.

5. Test brightness control in the ControlMyMonitor GUI. If VCP code `10` is missing, press **F9**, choose the loading mode for specified VCP codes, enter `10`, enable retries if needed, and refresh.

   Test a write from PowerShell (replace the ID with your own):

   ```powershell
   & "$HOME\Tools\ControlMyMonitor\ControlMyMonitor.exe" /SetValue GWD1580 10 100
   ```

   Confirm the physical monitor's brightness changes before proceeding.

## Configuration

Edit the variables at the top of `MonitorWatcher.ps1`:

| Variable | Default | Purpose |
| --- | --- | --- |
| `$monitorId` | `GWD1580` | Target monitor ID |
| `$utility` | `$HOME\Tools\ControlMyMonitor\ControlMyMonitor.exe` | Dependency path |
| `$logPath` | `$PSScriptRoot\MonitorWatcher.log` | Log beside the script |
| `$brightness` | `100` | Target brightness |
| `$pollInterval` | `2` | Poll interval (seconds) |
| `$initializationDelayMs` | `500` | Startup delay (ms) |
| `$retryIntervalMs` | `250` | Verification delay (ms) |
| `$maxAttempts` | `5` | Attempts per connection |

If using an older copy of the script, set `$logPath = "$PSScriptRoot\MonitorWatcher.log"` to keep the log in the project directory.

Run manually with `.\MonitorWatcher.ps1` from the project directory. Reconnect the monitor to test it; **Ctrl+C** stops the watcher. An already-connected monitor is treated as a new connection at startup. Brightness is adjusted only on connection, not on every poll.

## Automatic startup

Open Task Scheduler (`Win+R` → `taskschd.msc`) and select **Create Task**.

| Setting | Value |
| --- | --- |
| Name | MonitorWatcher |
| General | Run only when user is logged on; no elevated privileges |
| Trigger | At log on (your account) |
| Action: Program | `C:\Windows\System32\conhost.exe` |
| Action: Arguments | `--headless powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -File "C:\Users\YOUR_USERNAME\Scripts\MonitorWatcher\MonitorWatcher.ps1"` |
| Action: Start in | `C:\Users\YOUR_USERNAME\Scripts\MonitorWatcher` |
| Settings | Allow task to be run on demand; disable the execution time limit; do not start a new instance |

Replace `YOUR_USERNAME` with your actual account folder. Disable the AC-power-only and stop-on-battery conditions if the watcher should also run on battery. If headless Console Host is unsupported, use `powershell.exe` as the program and omit `--headless powershell.exe` from the arguments; a brief console flash may occur.

Save the task, run it, and reconnect the monitor. Stop any manual instance first.

```powershell
# Inspect task status
Get-ScheduledTask -TaskName "MonitorWatcher" | Select-Object TaskName, State

# Restart after editing or moving the script
Stop-ScheduledTask -TaskName "MonitorWatcher"
Start-ScheduledTask -TaskName "MonitorWatcher"

# Diagnostics
Get-ScheduledTaskInfo -TaskName "MonitorWatcher"
```

If the project moves, update the task's script argument and working directory.

## Logging

`MonitorWatcher.log` is created beside the script and records timestamps with `INFO`, `WARN`, and `ERROR` levels.

```text
[2026-12-18 14:30:00] [INFO] MonitorWatcher started.
[2026-12-18 14:30:01] [INFO] Arzopa connected.
[2026-12-18 14:30:02] [INFO] Brightness verified at 100% (attempt 1).
```

From the project directory:

```powershell
# Watch the last 20 lines and new entries (like tail -f)
Get-Content .\MonitorWatcher.log -Tail 20 -Wait

# Read the entire log
Get-Content .\MonitorWatcher.log

# Find warnings and errors
Select-String -Path .\MonitorWatcher.log -Pattern '\[WARN\]', '\[ERROR\]'
```

Press **Ctrl+C** to stop viewing the log without stopping the scheduled task. Logs are appended and excluded from Git. Log rotation is not implemented.

## Troubleshooting

- **No brightness adjustment:** Verify VCP code `10` in ControlMyMonitor, use the correct monitor ID, and increase the delays if communication is intermittent.
- **Task exits or no log appears:** Check task paths, execution policy, and the last execution result. Run the script manually to reveal errors.
- **Script remains running:** This is expected; the watcher continuously polls for connection changes.
- **Limitations:** Only one configured monitor is supported, some monitors lack DDC/CI support, and very rapid reconnects between polls may be missed.

ControlMyMonitor is developed by NirSoft. MonitorWatcher is an independent project and is not affiliated with NirSoft or Arzopa.

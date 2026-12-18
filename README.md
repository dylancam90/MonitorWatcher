# MonitorWatcher

A small Windows PowerShell utility that automatically restores the brightness of an external monitor when it connects. It was built for an Arzopa A1 Gamut USB-C portable monitor, which does not always retain the desired brightness after being disconnected.

MonitorWatcher detects the display through Windows Management Instrumentation (WMI) and uses NirSoft's ControlMyMonitor to communicate with it over DDC/CI. Its default behavior is to set the monitor's hardware brightness to 100%, verify the result, and retry when necessary.

## Features

- Detects the target monitor by its hardware ID.
- Adjusts brightness on connection, not continuously while connected.
- Verifies brightness after each adjustment.
- Retries up to five times if communication fails.
- Records timestamped informational messages, warnings, and errors.
- Can run in the background at Windows logon using Task Scheduler.
- Does not require elevated privileges for normal use.

## Requirements

- Windows with Windows PowerShell 5.1 (the script uses Windows-specific WMI classes).
- An external monitor that accepts DDC/CI brightness commands over its connection.
- [ControlMyMonitor](https://www.nirsoft.net/utils/control_my_monitor.html) by NirSoft.

**ControlMyMonitor is required at runtime by this implementation.** It is not included in this repository. PowerShell handles connection detection and logging, while the executable handles reading and writing actual monitor brightness. Replacing that dependency with calls to the native Windows monitor configuration API would require a different implementation.

ControlMyMonitor is a portable freeware utility; it does not need an installer. Download it directly from the developer:

- [Official documentation](https://www.nirsoft.net/utils/control_my_monitor.html)
- [Official ZIP download](https://www.nirsoft.net/utils/controlmymonitor.zip)

The utility is distributed separately under NirSoft's own terms. Keeping the dependency out of Git avoids committing third-party binaries and local configuration.

## Installation

All commands below should be run in native Windows PowerShell, not WSL.

### 1. Install ControlMyMonitor

Create the directories:

```powershell
New-Item -ItemType Directory -Force -Path "$HOME\Tools\ControlMyMonitor"
New-Item -ItemType Directory -Force -Path "$HOME\Scripts"
```

Download the official ZIP and extract **all** of its contents into the ControlMyMonitor directory. If the ZIP is in Downloads, for example:

```powershell
Expand-Archive -LiteralPath "$HOME\Downloads\controlmymonitor.zip" `
    -DestinationPath "$HOME\Tools\ControlMyMonitor"
```

The executable should now be located at:

```text
%USERPROFILE%\Tools\ControlMyMonitor\ControlMyMonitor.exe
```

### 2. Identify your monitor

Connect your external monitor and run:

```powershell
Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorID |
    Select-Object InstanceName, Active
```

Unplug the external display and repeat the command. The entry that disappears belongs to the external monitor.

For example, an instance name beginning with `DISPLAY\GWD1580\` has a short hardware ID of `GWD1580`. This is the default in the script because it identifies the original Arzopa display. Other displays may use different IDs.

In ControlMyMonitor, you can also select the desired monitor and use **Ctrl+M** to copy its identifying strings, including the short monitor ID. Use a unique ID rather than the primary/secondary display position.

### 3. Test brightness control

Open ControlMyMonitor and select the external display. VCP code `10` (hexadecimal 0x10) represents brightness.

If the brightness command is missing or appears intermittently, open **Advanced Options (F9)** and select the loading mode that queries only specified VCP codes. Enter `10`, enable retrying a failed read if available, and refresh. Querying only brightness helped when testing the Arzopa A1 Gamut.

Once brightness appears as a read/write option, test changing it in the GUI. Then test the command-line interface:

```powershell
$utility = "$HOME\Tools\ControlMyMonitor\ControlMyMonitor.exe"
$monitorId = "GWD1580" # Replace with your own monitor's short ID

Start-Process -FilePath $utility -ArgumentList "/SetValue", $monitorId, "10", "100" -Wait

$process = Start-Process -FilePath $utility `
    -ArgumentList "/GetValue", $monitorId, "10" -Wait -PassThru

$process.ExitCode
```

If the write succeeds and the supported maximum is 100, the monitor should report 100. Confirm the actual setting in the monitor's on-screen display. Unlike a conventional success code, ControlMyMonitor's `/GetValue` returns the requested VCP value through the process exit code.

Do not proceed with automation until you have confirmed that brightness can be written and read reliably.

### 4. Install the script

Download or clone this repository. From the repository root, copy the script into your user Scripts directory:

```powershell
Copy-Item .\MonitorWatcher.ps1 -Destination "$HOME\Scripts\MonitorWatcher.ps1"
```

An existing installation will be replaced by this copy. Stop any running scheduled task before updating the script.

Edit the configuration variables at the top of the installed script if necessary. The default installation layout is:

```text
%USERPROFILE%\
├── Tools\
│   └── ControlMyMonitor\
│       ├── ControlMyMonitor.exe
│       └── (other files from the official ZIP)
└── Scripts\
    ├── MonitorWatcher.ps1
    └── MonitorWatcher.log     # Created automatically when the script runs
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `$monitorId` | `GWD1580` | Short ID of the target monitor |
| `$utility` | `$HOME\Tools\ControlMyMonitor\ControlMyMonitor.exe` | Path to the dependency |
| `$logPath` | `$HOME\Scripts\MonitorWatcher.log` | Log file location (its parent folder must exist) |
| `$brightness` | `100` | Target brightness, 0–100 |
| `$pollInterval` | `2` | Connection polling interval in seconds |
| `$initializationDelayMs` | `500` | Delay after connection, in milliseconds |
| `$retryIntervalMs` | `250` | Delay between writing and reading brightness, in milliseconds |
| `$maxAttempts` | `5` | Maximum adjustment attempts per connection |

The timing values are starting points: increase the initialization or verification delay if the monitor needs more time to respond. Leave the polling interval at two seconds unless you have a reason to change it.

## Usage

To run the watcher manually:

```powershell
& "$HOME\Scripts\MonitorWatcher.ps1"
```

Disconnect and reconnect the monitor to test it. If the monitor is already connected at launch, it is treated as a new connection. The script will attempt to set the target brightness, then continue monitoring without overriding subsequent manual adjustments.

Stop a manually launched watcher with **Ctrl+C**. Avoid running a manual copy and a scheduled copy simultaneously.

If Windows blocks a downloaded script with an execution policy error, inspect the current policy using `Get-ExecutionPolicy -List`. Review the script and follow your organization's security policy before running it. A file downloaded from the internet may also carry a zone marker; `Unblock-File` removes that marker only for a file you have reviewed and trust. There is no need to disable Windows security protections globally.

## Automatic startup with Task Scheduler

MonitorWatcher is designed as a user-level background task, not a Windows service.

1. Press **Win+R**, enter `taskschd.msc`, and choose **Create Task**.
2. Name it `MonitorWatcher`. Use your account and select **Run only when user is logged on**. Leave **Run with highest privileges** unchecked.
3. Under **Triggers**, add an enabled **At log on** trigger for your account.
4. Under **Actions**, select **Start a program**. For a headless console, use the following configuration:

**Program/script**

```text
C:\Windows\System32\conhost.exe
```

**Add arguments**

```text
--headless powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -File "C:\Users\YOUR_USERNAME\Scripts\MonitorWatcher.ps1"
```

**Start in**

```text
C:\Users\YOUR_USERNAME\Scripts
```

Replace `YOUR_USERNAME` with your actual Windows account folder. Run `$HOME` in PowerShell if you need to find that path. The headless Console Host workaround prevents the brief visible console flash seen with some versions of Windows. If your Windows version does not support it, use `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` as the program and omit `--headless powershell.exe` from the arguments; a brief launch flash may remain.

5. Under **Conditions**, uncheck **Start the task only if the computer is on AC power** and **Stop if the computer switches to battery power** if the watcher should keep running on battery.
6. Under **Settings**, enable **Allow task to be run on demand**, disable **Stop the task if it runs longer than**, and set the multiple-instance behavior to **Do not start a new instance**.
7. Save, then right-click the task and select **Run**. Verify its state is **Running** and reconnect the monitor. Sign out and back in to confirm automatic startup.

### Manage the task from PowerShell

```powershell
# Check task state
Get-ScheduledTask -TaskName "MonitorWatcher" | Select-Object TaskName, State

# Start or stop it
Start-ScheduledTask -TaskName "MonitorWatcher"
Stop-ScheduledTask -TaskName "MonitorWatcher"

# Disable or re-enable automatic execution
Disable-ScheduledTask -TaskName "MonitorWatcher"
Enable-ScheduledTask -TaskName "MonitorWatcher"
```

After editing the installed script, stop and restart the scheduled task to load the changes.

## Logging

The first time the watcher runs, it creates:

```text
%USERPROFILE%\Scripts\MonitorWatcher.log
```

Each entry includes a local timestamp, a level (`INFO`, `WARN`, or `ERROR`), and a message. It records startup, connection and disconnection events, verified brightness, retry failures, and unexpected errors. The watcher also sends the same messages to the console when run manually.

Example:

```text
[2026-12-18 14:30:00] [INFO] MonitorWatcher started.
[2026-12-18 14:30:01] [INFO] Arzopa connected.
[2026-12-18 14:30:02] [INFO] Brightness verified at 100% (attempt 1).
[2026-12-18 14:32:15] [INFO] Arzopa disconnected.
```

### Watch logs live

```powershell
Get-Content "$HOME\Scripts\MonitorWatcher.log" -Tail 20 -Wait
```

This is similar to `tail -n 20 -f` on Linux. Press **Ctrl+C** to stop the log viewer; the background task continues running.

Other useful commands:

```powershell
# Read the entire log
Get-Content "$HOME\Scripts\MonitorWatcher.log"

# Read the last 50 entries
Get-Content "$HOME\Scripts\MonitorWatcher.log" -Tail 50

# Find warnings and errors
Select-String -Path "$HOME\Scripts\MonitorWatcher.log" -Pattern '\[WARN\]', '\[ERROR\]'
```

Logs are appended rather than overwritten at startup. Log rotation is not currently implemented. If you want to clear the log, stop the watcher first, run `Clear-Content "$HOME\Scripts\MonitorWatcher.log"`, and restart the task. Logs are local diagnostic data and should not be committed.

## How it works

1. Poll Windows' `WmiMonitorID` class for an active display that matches the target ID.
2. Compare the current connection state with the previous state.
3. When a connection is detected, wait briefly for the monitor to initialize.
4. Invoke ControlMyMonitor's `/SetValue` command for VCP code 0x10.
5. Read the value using `/GetValue` and compare it with the configured target.
6. Retry up to the configured maximum if verification fails.
7. Wait for the next connection; preserve the previous state if a WMI query fails.

The script does not emulate physical button clicks or alter graphics-driver color settings.

## Troubleshooting and limitations

- **No brightness control:** Some displays expose only a subset of DDC/CI commands. Test VCP 0x10 manually. Try a different USB-C port or HDMI with separate power if communication is unreliable. The display must support the command; a script cannot add missing firmware functionality.
- **Brightness command absent or intermittent:** Use the single-code query mode described above, allow more initialization time, and consult the monitor manufacturer about adequate power.
- **No log file:** Confirm the configured log directory exists, the executable path is correct, and the task is running in your logged-in user session. Try running the script manually to see errors.
- **Task exits unexpectedly:** Check the log and the task's last run result. Confirm the execution time limit is disabled, the task is not stopped on battery, and the paths are correct.
- **Console flash:** Use the headless Console Host configuration, if supported.
- **Rapid unplug/replug:** Polling can miss a disconnect/reconnect that happens entirely between polls. Event-driven device notifications are a possible future improvement.
- **Repeated failure:** Once all attempts are exhausted, the watcher logs an error and waits for a new connection rather than writing continuously. It does not currently impose a separate timeout on an unresponsive ControlMyMonitor process.

## Project files

| File | Purpose |
| --- | --- |
| `MonitorWatcher.ps1` | PowerShell watcher |
| `README.md` | Setup, configuration, and usage documentation |
| `.gitignore` | Excludes local logs, third-party tools and generated archives |

## References

- [NirSoft ControlMyMonitor documentation and license](https://www.nirsoft.net/utils/control_my_monitor.html)
- [Microsoft: Get-CimInstance](https://learn.microsoft.com/en-us/powershell/module/cimcmdlets/get-ciminstance)
- [Microsoft: WmiMonitorID](https://learn.microsoft.com/en-us/windows/win32/wmicoreprov/wmimonitorid)
- [Microsoft: Task Scheduler](https://learn.microsoft.com/en-us/windows/win32/taskschd/task-scheduler-start-page)
- [PowerShell console-window flash discussion](https://github.com/PowerShell/PowerShell/issues/3028)

ControlMyMonitor is a third-party utility by NirSoft; this project is not affiliated with its author. Its original distribution and license remain separate from this repository.

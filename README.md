# WinBox

**English** | [简体中文](README.zh-CN.md)

WinBox is a lightweight toolkit for Windows automation. Its current tool, **AutoTheme**, switches Windows and apps that follow the system setting between light and dark at local sunrise and sunset. It can get your location from Windows or use a fixed city or custom coordinates.

AutoTheme calculates sunrise and sunset locally. It runs through Windows Task Scheduler under your user account, without administrator rights or a resident background process.

## Quick start

### 1. Get the project

Clone the repository and enter the project folder in PowerShell. If you already have a copy, open PowerShell in that folder and continue to step 2.

```powershell
git clone https://github.com/Jankinsu/WinBox.git
cd WinBox
```

### 2. Install AutoTheme

```powershell
.\src\AutoTheme\Install.ps1
```

If the WinBox location window appears, select **Request Windows location** and allow access if Windows asks. The installer keeps any existing fixed city or custom coordinates. Keep the project folder in place after installation because the scheduled tasks use its absolute path.

### 3. Verify the result

Look for `[DONE] AutoTheme installed` in the installer summary. Then check the location and today's switching times.

```powershell
.\src\AutoTheme\Location.ps1 Status
```

The summary shows the effective location and today's light and dark switching times in the displayed time zone. Add `-Details` for coordinates and location diagnostics. This command does not change settings. The labels follow the regional format language (Chinese or English).

## Common actions

Run the commands from the project folder. Each example is a separate operation.

### Enable or retry automatic location

```powershell
.\src\AutoTheme\Location.ps1 Auto
```

This replaces a fixed location with automatic location and prints the effective location and task update result. Add `-Verbose` to see the individual tasks.

### List available cities

```powershell
.\src\AutoTheme\Location.ps1 List
```

### Switch to a fixed city

```powershell
.\src\AutoTheme\Location.ps1 Set -City 'Shanghai'
```

Built-in cities accept Chinese and English names. This command also creates the tasks on a fresh setup.

### Add a personal city

```powershell
.\src\AutoTheme\Location.ps1 Add -City 'Chengdu' -Latitude 30.5728 -Longitude 104.0668
```

`Add` saves a candidate city. To activate it, run `Set -City 'Chengdu'` with the same script. See the [location guide](docs/auto-theme.md#location) for custom coordinates, time zones, and sunrise or sunset offsets.

### Synchronize the theme now

```powershell
.\src\AutoTheme\AutoTheme.ps1 -Mode Sync
```

To force a theme temporarily, use `-Mode Light` or `-Mode Dark`. The next scheduled synchronization can change it again.

## How it works

- **Sunrise and sunset** apply the mode that fits the current time. Sign-in and supported wake events also synchronize the theme.
- **Automatic location** can refresh at sign-in, after a supported wake event, and during the daily schedule refresh. If a location request fails, AutoTheme uses the last usable location. With no usable location, it falls back to Xi'an.
- **While the PC sleeps**, scheduled tasks do not wake it. Some apps may need to refresh or restart to reflect a theme change. Apps with independent themes may keep their own setting.

## Uninstall

```powershell
.\src\AutoTheme\Uninstall.ps1
```

This removes the AutoTheme scheduled tasks. Your local location settings and the current Windows theme are kept.

## Documentation

- [AutoTheme guide and troubleshooting](docs/auto-theme.md)
- [Architecture and scheduled task design](docs/architecture.md)
- [Windows location verification](docs/location-probe.md)

The AutoTheme scripts live in [`src/AutoTheme/`](src/AutoTheme/), shared task helpers in [`src/Common/`](src/Common/), and PowerShell checks in [`tests/`](tests/). The roadmap includes network diagnostics, SSH/SCP helpers, system utilities, and development environment setup.

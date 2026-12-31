# WinBox

**English** | [简体中文](README.zh-CN.md)

A lightweight Windows automation toolkit built primarily with PowerShell and native Windows capabilities.

## Design Philosophy

- Native first
- Lightweight
- No unnecessary background services
- Scriptable
- Reversible
- Modular

## Current Tools

### AutoTheme

Changes the Windows and app default color modes using local sunrise and sunset times. It runs as short PowerShell tasks and does not keep a process running in the background.

- Sunrise and sunset are calculated offline.
- Xi'an coordinates and China Standard Time are the defaults.
- Switch cities with one command, add personal presets, or enter custom coordinates.
- Scheduled tasks synchronize the theme at sunrise and sunset, at sign-in, and after a supported resume event.
- Tasks run as the current user and do not require administrator rights.

## Quick Start

For the default location, Xi'an, run the installer in PowerShell from the repository root.

```powershell
.\src\AutoTheme\Install.ps1
```

For a different location, run `Set` directly. It also handles first-time installation. Run each line separately.

```powershell
.\src\AutoTheme\Location.ps1 List
.\src\AutoTheme\Location.ps1 Set -City 'Shanghai'
.\src\AutoTheme\Location.ps1 Add -City 'Chengdu' -Latitude 30.5728 -Longitude 104.0668
.\src\AutoTheme\Location.ps1 Set -City 'Chengdu'
```

`Add` saves a city to the list. `Set` selects the city, updates the scheduled tasks, and synchronizes the theme. Built-in cities accept Chinese and English names, such as `上海` and `Shanghai`. See the [AutoTheme guide](docs/auto-theme.md#location) for manual coordinates, time zones, and sunrise or sunset offsets.

Uninstall scheduled tasks:

```powershell
.\src\AutoTheme\Uninstall.ps1
```

Manual operation:

```powershell
.\src\AutoTheme\AutoTheme.ps1 -Mode Light
.\src\AutoTheme\AutoTheme.ps1 -Mode Dark
.\src\AutoTheme\AutoTheme.ps1 -Mode Sync
```

## Repository Structure

- `src/AutoTheme/`: theme switching, solar calculation, configuration, installer, and uninstaller.
- `src/Common/`: shared Task Scheduler helpers.
- `docs/`: design and usage documentation.
- `tests/`: lightweight PowerShell checks.

## Scheduling and Timing

When Windows is running, the scheduled task targets the calculated sunrise and sunset minute. The acceptance target is to switch within five minutes. The task runs `Sync` at both event times so a delayed or missed trigger still selects the correct current mode. Sign-in and the Windows `Power-Troubleshooter` resume event also run `Sync`. Windows must be awake and signed in to change the current user's desktop; tasks do not wake the computer.

Resume event availability can vary by hardware and Windows sleep mode. If a resume event is not emitted, sign-in synchronization still corrects the theme at the next sign-in.

## Limitations

- Coordinates and time zone must describe the same region.
- Polar day/night dates, invalid event offsets, and unsupported time zones produce a clear error.
- Apps that override the Windows default color mode may not follow the system setting.
- Existing apps may need to refresh or restart to reflect a color mode change.

## Roadmap

Potential future tools include network diagnostics, SSH/SCP helpers, system utilities, and development environment setup. They are not part of the first release.

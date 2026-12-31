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
- Choose a built-in city or set custom coordinates and a time zone in `src/AutoTheme/Config.local.psd1`.
- Scheduled tasks synchronize the theme at sunrise and sunset, at sign-in, and after a supported resume event.
- Tasks run as the current user and do not require administrator rights.

## Quick Start

Run the scripts from the repository root in PowerShell:

```powershell
.\src\AutoTheme\Install.ps1
```

To change the location, edit `src/AutoTheme/Config.local.psd1`. If the file is missing, copy `Config.local.example.psd1` from the same folder first. Set `City = 'Shanghai'` to select a preset, or omit `City` and set `Latitude` and `Longitude` in decimal degrees. Set `TimeZoneId` as well when using coordinates outside China Standard Time.

Available presets are `Beijing`, `Shanghai`, `Xian`, `Nanjing`, `Hangzhou`, `Luoyang`, and `Guangzhou`. Run the installer again after changing the location to update the scheduled tasks. See the [AutoTheme guide](docs/auto-theme.md#location) for examples and coordinates.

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

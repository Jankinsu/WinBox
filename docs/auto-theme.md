# AutoTheme

## Design

AutoTheme writes the current user's `AppsUseLightTheme` and `SystemUsesLightTheme` values under `HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`. It broadcasts a settings-change message after a change. Windows apps that use the system preference can follow it; apps with their own theme setting may not.

The calculation uses the [NOAA fractional-year solar equations](https://gml.noaa.gov/grad/solcalc/solareqns.PDF) and the standard 90.833 degree apparent sunrise/sunset zenith. It converts event instants into the configured Windows time zone, including daylight-saving rules. Polar day/night dates are reported as unsupported because no sunrise/sunset event exists.

## Location

### Automatic location

With no fixed location in the local configuration, the installer enables automatic location. Run `.\src\AutoTheme\Location.ps1 Auto` to enable it on an existing setup or retry foreground authorization. The command clears the fixed city, coordinates and time zone from the local configuration and keeps any sunrise or sunset offsets. In the foreground window, select **Request Windows location** and approve access if Windows prompts.

Windows location supplies the coordinates and the current Windows time zone is recorded with each accepted fix. Sign-in, resume and daily refresh can check for a new position at most once per hour. The hidden path checks access before asking Windows for a position. AutoTheme continues using the last accepted position when a request times out, permission is unavailable, or the position is unsuitable. Until the first accepted fix, it uses Xi'an. An accepted fix is no more than ten minutes old at the time of acquisition and has reported accuracy within 25 km. Cached coordinates are rounded to two decimal places and stored in the Git-ignored `src/AutoTheme/.location/` directory. WinBox does not call a separate IP geolocation web service.

After running `Auto`, check the `Effective location` line. It describes the location used to calculate the schedule. For a Windows or cached fix, AutoTheme reports the closest preset within 50 km and its distance, or displays the coordinates. The nearby name is an estimate based on the local catalog. `Set` switches back to a fixed city.

Run this read-only command from the repository root to inspect the location later.

```powershell
.\src\AutoTheme\Location.ps1 Status
```

| Field | Meaning |
| --- | --- |
| `Mode` | `Auto` follows Windows location. `Manual` uses a fixed city or custom coordinates. |
| `Source` | `Windows` is a successful fix, `Cached` is the last accepted fix after a failed refresh, `Default` is the Xi'an fallback, and `Manual` is the fixed location. |
| `Location`, `Latitude`, `Longitude` | The location label and coordinates used for the schedule. |
| `LastResult`, `Provider`, `AccuracyMeters` | The latest location result and the provider and reported accuracy of the accepted fix, when available. |
| `LightAt`, `DarkAt` | Today's switching times in the displayed time zone, including the configured offsets. |

See the [Windows location verification guide](location-probe.md) for testing the foreground and scheduled paths.

### City commands

Run these commands separately in PowerShell from the repository root. `List` shows built-in and personal cities.

```powershell
.\src\AutoTheme\Location.ps1 List
.\src\AutoTheme\Location.ps1 Set -City 'Shanghai'
.\src\AutoTheme\Location.ps1 Add -City 'Chengdu' -Latitude 30.5728 -Longitude 104.0668
.\src\AutoTheme\Location.ps1 Set -City 'Chengdu'
.\src\AutoTheme\Location.ps1 Set -City 'Xian'
```

- `Add` requires latitude and longitude in decimal degrees and a name that is unique across the list. It saves the city in the Git-ignored `src/AutoTheme/Locations.local.json`. For locations outside China Standard Time, pass the Windows time zone ID with `-TimeZoneId`.
- `Set` accepts either name in the table for built-in cities. It saves the selection in `Config.local.psd1`, uses the selected city's time zone, and preserves sunrise and sunset offsets. It registers the scheduled tasks on a fresh setup or updates them on an existing setup, then synchronizes the theme immediately.
- After `Set` succeeds, look for `Installation completed.` in the output. The printed `Sunrise` and `Sunset` times include the configured offsets and use the selected city's time zone.

### Manual configuration

Edit `src/AutoTheme/Config.local.psd1` to use a fixed location or set offsets. If the local file does not exist, run this command from the repository root to create it. Git ignores the local file.

```powershell
Copy-Item .\src\AutoTheme\Config.local.example.psd1 .\src\AutoTheme\Config.local.psd1
```

Select a city in `Config.local.psd1`:

```powershell
@{
    City = 'Shanghai'
}
```

For a custom location, omit `City` and give the coordinates in decimal degrees. The time zone defaults to China Standard Time.

```powershell
@{
    Latitude = 34.25
    Longitude = 108.95
    TimeZoneId = 'China Standard Time'
}
```

Existing local files with custom coordinates still work. If you edit the file manually to select a preset, remove both coordinate entries before adding `City`. The `Set` command makes this change automatically.

| English name | Chinese name | Latitude | Longitude |
| --- | --- | ---: | ---: |
| `Beijing` | 北京 | 39.9042 | 116.4074 |
| `Shanghai` | 上海 | 31.2304 | 121.4737 |
| `Xian` | 西安 | 34.3416 | 108.9398 |
| `Nanjing` | 南京 | 32.0603 | 118.7969 |
| `Hangzhou` | 杭州 | 30.2741 | 120.1551 |
| `Luoyang` | 洛阳 | 34.6197 | 112.4539 |
| `Guangzhou` | 广州 | 23.1291 | 113.2644 |

The presets use approximate city center coordinates from [city coordinate references](https://www.w3ctool.com/tools/coordinate-converter), [the China city coordinate table](https://gmap.net/china-city-coordinates) and [the Luoyang municipal government location](https://en.wikipedia.org/wiki/Luoyang).

You can also set `SunriseOffsetMinutes` and `SunsetOffsetMinutes` in the local file. After editing, run `.\src\AutoTheme\Install.ps1` from the repository root to update the scheduled triggers and synchronize the theme. The installer prints the effective coordinates, time zone, and switching times with offsets applied.

## Scheduled Tasks

The installer registers tasks for daily schedule refresh, sunrise, sunset, sign-in, and the Windows `Microsoft-Windows-Power-Troubleshooter` resume event. Sunrise and sunset tasks both run `Sync`, so delayed starts evaluate the current time instead of forcing a stale Light or Dark value. Tasks run under the current user's interactive token with limited privileges. They do not wake a sleeping computer.

The sign-in synchronization waits 30 seconds so the desktop shell can finish starting. A synchronization also broadcasts the theme-change notification when the registry already matches the expected mode; this lets Explorer refresh a stale taskbar after startup or resume.

The runtime target is to switch within five minutes while Windows is awake. A resume event should synchronize promptly when Windows emits it. Windows sleep modes and hardware differ, so resume-event behavior must be verified on the target device.

## Commands

```powershell
.\src\AutoTheme\AutoTheme.ps1 -Mode Light
.\src\AutoTheme\AutoTheme.ps1 -Mode Dark
.\src\AutoTheme\AutoTheme.ps1 -Mode Sync
.\src\AutoTheme\Install.ps1
.\src\AutoTheme\Uninstall.ps1
```

## Troubleshooting

- If a city name is rejected, run `.\src\AutoTheme\Location.ps1 List` to see the available names. To use an additional city, run `Add` before `Set`.
- If updating the tasks fails, `Set` attempts to restore the previous configuration and tasks. If the script reports a rollback failure, run `Set` again or use `Install.ps1` to rebuild the tasks from the current configuration.
- Run `.\src\AutoTheme\Solar.ps1` from the repository root to preview today's sunrise and sunset for the configured location. The preview displays the astronomical times before applying offsets.
- Run `AutoTheme.ps1 -Mode Sync` to inspect calculated times and correct the current mode.
- Check `%LOCALAPPDATA%\WinBox\Logs\AutoTheme.log` for errors from scheduled execution.
- Verify the configured coordinates and time zone are for the same region.
- Inspect the `WinBox-AutoTheme-*` tasks in Task Scheduler. They are registered for the current user and do not require elevation.

# Architecture

WinBox groups small Windows automation tools by function. Each script can run manually, and scheduled work is delegated to Windows Task Scheduler. Scripts are short-lived; there is no resident service or tray application.

AutoTheme is organized into these scripts:

- `Solar.ps1` calculates local sunrise and sunset and loads validated configuration.
- `AutoTheme.ps1` decides the desired mode and updates the current user's Windows color mode.
- `TaskScheduler.ps1` creates, refreshes, and removes AutoTheme tasks.
- `Install.ps1` and `Uninstall.ps1` manage the task lifecycle.
- `Location.ps1` lists and adds cities, saves the selected location, and calls the installer to apply it. If the installer fails, it attempts to restore the previous configuration and scheduled tasks.

`Config.psd1` selects Xi'an as the default city. `CityCatalog.ps1` loads built-in cities from `Locations.psd1` and personal cities from `Locations.local.json`. `Solar.ps1` uses that catalog and the optional `Config.local.psd1` to resolve the active location. The installer, theme synchronization, and daily schedule refresh all use that same configuration.

Scheduled tasks use the current user's interactive token and least privilege because the theme values are under `HKCU`. Task actions use absolute script paths so their behavior does not depend on the working directory. They start PowerShell through the Windows Script Host helper `src/Common/RunHidden.vbs`; this launches the console process hidden from its start and avoids a visible console flash when a task runs in the signed-in session.

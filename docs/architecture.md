# Architecture

WinBox groups small Windows automation tools by function. Each script can run manually, and scheduled work is delegated to Windows Task Scheduler. Scripts are short-lived; there is no resident service or tray application.

AutoTheme separates four concerns:

- `Solar.ps1` calculates local sunrise and sunset and loads validated configuration.
- `AutoTheme.ps1` decides the desired mode and updates the current user's Windows color mode.
- `TaskScheduler.ps1` creates, refreshes, and removes AutoTheme tasks.
- `Install.ps1` and `Uninstall.ps1` manage the task lifecycle.

`Config.psd1` selects Xi'an as the default city, and `Locations.psd1` maps city names to coordinates. `Solar.ps1` resolves the location from those files and the optional `Config.local.psd1`. The installer, theme synchronization, and daily schedule refresh all use that same configuration.

Scheduled tasks use the current user's interactive token and least privilege because the theme values are under `HKCU`. Task actions use absolute script paths so their behavior does not depend on the working directory. They start PowerShell through the Windows Script Host helper `src/Common/RunHidden.vbs`; this launches the console process hidden from its start and avoids a visible console flash when a task runs in the signed-in session.

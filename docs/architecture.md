# Architecture

WinBox groups small Windows automation tools by function. Each script can run manually, and scheduled work is delegated to Windows Task Scheduler. Scripts are short-lived; there is no resident service or tray application.

AutoTheme is organized into these scripts:

- `Solar.ps1` calculates local sunrise and sunset and loads validated configuration.
- `AutoTheme.ps1` decides the desired mode and updates the current user's Windows color mode.
- `TaskScheduler.ps1` creates, refreshes, and removes AutoTheme tasks.
- `Install.ps1` and `Uninstall.ps1` manage the task lifecycle.
- `Location.ps1` lists and adds cities, saves the selected location, and calls the installer to apply it. If the installer fails, it attempts to restore the previous configuration and scheduled tasks.

`Config.psd1` supplies Xi'an as the fallback. `CityCatalog.ps1` loads built-in cities from `Locations.psd1` and personal cities from `Locations.local.json`. `Solar.ps1` uses the catalog, optional local settings and cached Windows location to resolve the active location. `WindowsLocation.ps1` builds and invokes the WinRT helper, throttles refresh attempts across task processes, and stores the last usable position. The installer can request access in the foreground. Sign-in, resume and daily refresh use the helper's silent path, and sunrise and sunset read the resolved configuration without requesting location.

Scheduled tasks use the current user's interactive token and least privilege because the theme values are under `HKCU`. Task actions use absolute script paths so their behavior does not depend on the working directory. They start PowerShell through the Windows Script Host helper `src/Common/RunHidden.vbs`; this launches the console process hidden from its start and avoids a visible console flash when a task runs in the signed-in session.

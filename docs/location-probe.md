# Windows location verification

This probe checks the two Windows paths AutoTheme needs before enabling automatic location. It does not change the configured city, theme, or production scheduled tasks.

Run the commands in order from the repository root in an interactive PowerShell session:

```powershell
.\tests\LocationProbe.ps1 Foreground
.\tests\LocationProbe.ps1 Scheduled
```

1. In **WinBox automatic location**, click **Request Windows location** and allow access if Windows prompts. The foreground command prints the result. Record whether Windows displayed a first-time consent prompt or access was already granted.
2. Run **Scheduled** and watch for any window or permission prompt. The script creates a uniquely named, on-demand task under the current user's interactive account with limited privileges. The task runs through the same `wscript.exe` and `RunHidden.vbs` launcher as AutoTheme. The script removes the temporary task when the run ends.
3. The foreground result must show `Status=Located`. The scheduled result must show `TaskResult=0x00000000` and `Status=Located`, with no window or permission prompt observed. A tray location indicator is separate from an application window.

The probe uses the regular locally built AutoTheme location executable for both reads, so Windows sees the same location requester. The hidden path checks existing access before requesting a fix. Each run records only the result, source, reported accuracy, and fix time under `tests/.location-probe/`. It validates the coordinates in memory and omits them from the output.

With permission denied, the foreground result reports `PermissionDenied`. If the hidden process cannot confirm access, it reports `PermissionUnavailable`. If Windows is authorized but cannot return a fix, the result includes the exception type and HRESULT. A failure on either path leaves the existing AutoTheme trigger wiring in place.

On the development machine, both paths returned a Wi-Fi fix and the temporary task returned `0x00000000`. The system showed no separate consent prompt after the user clicked the request button. An account that still needs to grant Windows consent, as well as real sign-in, resume and daily triggers, requires separate verification.

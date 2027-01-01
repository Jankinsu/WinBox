[CmdletBinding()]
param([switch] $RequestLocation)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Solar.ps1')
. (Join-Path $PSScriptRoot '..\Common\TaskScheduler.ps1')

try {
    $config = Get-AutoThemeConfig
    if ($config.LocationMode -eq 'Auto' -and ($RequestLocation -or
        -not (Test-Path -LiteralPath (Join-Path $PSScriptRoot '.location\WinBoxLocation.exe') -PathType Leaf) -or
        -not (Get-AutoThemeLocationState))) {
        'Requesting Windows location...'
        $locationResult = Update-AutoThemeLocation -Config $config -AllowPrompt
        "Location result: $locationResult"
        $config = Get-AutoThemeConfig
    }
    $times = Get-AutoThemeSolarTimes -Config $config

    'WinBox - AutoTheme Installer'
    "Effective location: $(Get-AutoThemeLocationLabel -Config $config)"
    "Latitude: $($config.Latitude)"
    "Longitude: $($config.Longitude)"
    "Time zone: $($config.TimeZoneId)"
    'Sunrise: {0:HH:mm}' -f $times.Sunrise
    'Sunset: {0:HH:mm}' -f $times.Sunset
    'Creating or updating tasks...'

    $refreshAction = New-AutoThemeAction -ScriptArguments @('-Mode', 'Refresh')
    $refreshAt = (Get-Date).Date.AddMinutes(5)
    Register-AutoThemeTask -Name 'WinBox-AutoTheme-Refresh' -Action $refreshAction -Trigger (New-ScheduledTaskTrigger -Daily -At $refreshAt) -StartWhenAvailable
    Update-AutoThemeSolarTasks -Config $config
    if ($config.LocationMode -eq 'Auto') { Set-AutoThemeLocationSchedule -Config $config }
    Register-AutoThemeLogonSyncTask
    Register-AutoThemeResumeTask

    'Synchronizing current theme...'
    & (Join-Path $PSScriptRoot 'AutoTheme.ps1') -Mode Sync
    if ($LASTEXITCODE -ne 0) { throw "Theme synchronization failed (exit code $LASTEXITCODE)." }
    'Installation completed.'
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}

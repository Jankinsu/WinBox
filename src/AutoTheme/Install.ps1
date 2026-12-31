[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Solar.ps1')
. (Join-Path $PSScriptRoot '..\Common\TaskScheduler.ps1')

try {
    $config = Get-AutoThemeConfig
    $configuredNow = Get-ConfiguredLocalNow -TimeZoneId ([string]$config.TimeZoneId)
    $events = Get-SunriseSunset -Date $configuredNow -Latitude ([double]$config.Latitude) -Longitude ([double]$config.Longitude) -TimeZoneId ([string]$config.TimeZoneId)
    $sunrise = $events.Sunrise.AddMinutes([double]$config.SunriseOffsetMinutes)
    $sunset = $events.Sunset.AddMinutes([double]$config.SunsetOffsetMinutes)

    'WinBox - AutoTheme Installer'
    "Latitude: $($config.Latitude)"
    "Longitude: $($config.Longitude)"
    "Time zone: $($config.TimeZoneId)"
    'Sunrise: {0:HH:mm}' -f $sunrise
    'Sunset: {0:HH:mm}' -f $sunset
    'Creating or updating tasks...'

    $refreshAction = New-AutoThemeAction -ScriptArguments @('-Mode', 'Refresh')
    $refreshAt = (Get-Date).Date.AddMinutes(5)
    Register-AutoThemeTask -Name 'WinBox-AutoTheme-Refresh' -Action $refreshAction -Trigger (New-ScheduledTaskTrigger -Daily -At $refreshAt) -StartWhenAvailable
    Update-AutoThemeSolarTasks -Config $config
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

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Light', 'Dark', 'Sync', 'LocationSync', 'Refresh')]
    [string] $Mode,
    [switch] $PassThru
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Solar.ps1')

function Get-CurrentTheme {
    $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if (-not (Test-Path -LiteralPath $path)) { throw "Theme registry key not found: $path" }
    $values = Get-ItemProperty -LiteralPath $path
    if ($null -eq $values.AppsUseLightTheme -or $null -eq $values.SystemUsesLightTheme) {
        throw 'Theme registry values AppsUseLightTheme and SystemUsesLightTheme are required.'
    }
    if ([int]$values.AppsUseLightTheme -notin @(0, 1) -or [int]$values.SystemUsesLightTheme -notin @(0, 1)) {
        throw 'Theme registry values must be 0 (Dark) or 1 (Light).'
    }
    if ([int]$values.AppsUseLightTheme -ne [int]$values.SystemUsesLightTheme) { return 'Mixed' }
    if ([int]$values.AppsUseLightTheme -eq 1) { return 'Light' }
    return 'Dark'
}

function Send-ThemeRefreshNotification {
    if (-not ('WinBox.ThemeNative' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace WinBox {
    public static class ThemeNative {
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
    }
}
'@
    }
    $result = [UIntPtr]::Zero
    [void][WinBox.ThemeNative]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 0x0002, 5000, [ref]$result)
}

function Set-Theme {
    param([Parameter(Mandatory)][ValidateSet('Light', 'Dark')][string] $Target)
    $current = Get-CurrentTheme
    if ($current -eq $Target) {
        Send-ThemeRefreshNotification
        "Theme is already set to $Target. Refreshed Windows theme notification."
        return
    }

    $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    $value = if ($Target -eq 'Light') { 1 } else { 0 }
    foreach ($name in @('AppsUseLightTheme', 'SystemUsesLightTheme')) {
        New-ItemProperty -LiteralPath $path -Name $name -Value $value -PropertyType DWord -Force | Out-Null
    }
    Send-ThemeRefreshNotification

    "Current theme: $current"
    "Target theme: $Target"
    'Theme switched successfully.'
}

try {
    if ($Mode -in @('Light', 'Dark')) {
        Set-Theme -Target $Mode
        exit 0
    }

    $config = Get-AutoThemeConfig
    $needsScheduleUpdate = $Mode -eq 'Refresh'
    if ($Mode -in @('LocationSync', 'Refresh') -and $config.LocationMode -eq 'Auto') {
        $null = Update-AutoThemeLocation -Config $config
        $config = Get-AutoThemeConfig
        $needsScheduleUpdate = $needsScheduleUpdate -or -not (Test-AutoThemeLocationSchedule -Config $config)
    }

    $times = Get-AutoThemeSolarTimes -Config $config
    $target = Get-ExpectedTheme -Now $times.Now -Sunrise $times.Sunrise -Sunset $times.Sunset
    if ($PassThru) {
        Set-Theme -Target $target | ForEach-Object { Write-Verbose $_ }
    }
    else {
        "Sunrise: {0:HH:mm}" -f $times.Sunrise
        "Sunset: {0:HH:mm}" -f $times.Sunset
        "Current: {0:HH:mm}" -f $times.Now
        "Expected theme: $target"
        Set-Theme -Target $target
    }
    if ($needsScheduleUpdate) {
        . (Join-Path $PSScriptRoot '..\Common\TaskScheduler.ps1')
        Update-AutoThemeSolarTasks -Config $config
        if ($config.LocationMode -eq 'Auto') { Set-AutoThemeLocationSchedule -Config $config }
    }
    if ($PassThru) { $target }
    exit 0
}
catch {
    $message = $_.Exception.Message
    try {
        $logDirectory = Join-Path $env:LOCALAPPDATA 'WinBox\Logs'
        New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
        Add-Content -LiteralPath (Join-Path $logDirectory 'AutoTheme.log') -Value ('{0:u} {1}' -f (Get-Date), $message)
    }
    catch { }
    if ($PassThru) { throw }
    Write-Error $message -ErrorAction Continue
    exit 1
}

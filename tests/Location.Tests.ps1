$ErrorActionPreference = 'Stop'
$testRoot = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ("WinBox-Location-{0}" -f [guid]::NewGuid()))
$taskStore = @{}
$failure = @{ TaskName = '' }

# Keep the installer and scheduling logic real, but intercept changes to Windows.
function Get-ScheduledTask {
    param($TaskPath)
    foreach ($name in $taskStore.Keys) { [pscustomobject]@{ TaskName = $name } }
}
function Export-ScheduledTask {
    param($TaskPath, $TaskName)
    $taskStore[$TaskName]
}
function Register-ScheduledTask {
    param($TaskPath, $TaskName, $Action, $Trigger, $Principal, $Settings, $Xml, [switch] $Force)
    if ($TaskName -eq $failure.TaskName) {
        $failure.TaskName = ''
        throw 'Test registration failure'
    }
    $taskStore[$TaskName] = if ($Xml) { $Xml } else { $Trigger }
}
function Unregister-ScheduledTask {
    [CmdletBinding(SupportsShouldProcess)]
    param($InputObject)
    $taskStore.Remove($InputObject.TaskName)
}
function New-ScheduledTaskTrigger { param([switch] $Daily, $At) $At }
function New-ScheduledTaskAction { param($Execute, $Argument) $Argument }
function New-ScheduledTaskPrincipal { param($UserId, $LogonType, $RunLevel) $UserId }
function New-ScheduledTaskSettingsSet {
    param([switch] $AllowStartIfOnBatteries, [switch] $DontStopIfGoingOnBatteries, $MultipleInstances, $ExecutionTimeLimit, [switch] $StartWhenAvailable)
}

try {
    foreach ($name in @('AutoTheme', 'Common')) {
        $source = Join-Path $PSScriptRoot "..\src\$name"
        $destination = New-Item -ItemType Directory -Path (Join-Path $testRoot.FullName $name)
        Get-ChildItem -LiteralPath $source -File |
            Where-Object { $_.Name -notlike '*.local.*' -and $_.Name -notlike '*.tmp*' } |
            Copy-Item -Destination $destination.FullName
    }
    $autoTheme = Join-Path $testRoot.FullName 'AutoTheme'
    $location = Join-Path $autoTheme 'Location.ps1'
    $configPath = Join-Path $autoTheme 'Config.local.psd1'
    Set-Content -LiteralPath (Join-Path $autoTheme 'AutoTheme.ps1') -Value 'param($Mode) exit 0'

    if (@(& $location List).Count -ne 7) { throw 'Expected seven built-in cities.' }
    & $location Add -City '成都' -Latitude 30.5728 -Longitude 104.0668 | Out-Null
    & $location Add -City "St. John's" -Latitude 47.5615 -Longitude -52.7126 -TimeZoneId 'Newfoundland Standard Time' | Out-Null
    if (Test-Path -LiteralPath $configPath) { throw 'Add should not select a city.' }
    if (@(& $location List).Count -ne 9) { throw 'Expected both added cities in the list.' }

    $duplicateError = $null
    try { & $location Add -City '上海' -Latitude 31 -Longitude 121 }
    catch { $duplicateError = $_.Exception.Message }
    if ($duplicateError -notlike '*already exists*') { throw 'Expected duplicate name rejection.' }

    Set-Content -LiteralPath $configPath -Value "@{ Latitude = 34.25; Longitude = 108.95; TimeZoneId = 'China Standard Time'; SunsetOffsetMinutes = 15 }"
    & $location Set -City '成都' | Out-Null
    $config = Import-PowerShellDataFile -LiteralPath $configPath
    if ($config.City -ne '成都' -or $config.ContainsKey('Latitude') -or $config.ContainsKey('Longitude') -or
        $config.SunsetOffsetMinutes -ne 15 -or $taskStore.Count -ne 5) {
        throw 'Set should save the city and preserve offsets while registering all tasks.'
    }
    $chengduTrigger = $taskStore['WinBox-AutoTheme-Dark']
    & $location Set -City 'Shanghai' | Out-Null
    if ($taskStore['WinBox-AutoTheme-Dark'] -eq $chengduTrigger) { throw 'The sunset trigger should change with the city.' }
    & $location Set -City "St. John's" | Out-Null
    $config = Import-PowerShellDataFile -LiteralPath $configPath
    if ($config.City -ne "St. John's") { throw 'Expected a city name with an apostrophe to round-trip.' }

    $previousConfig = Get-Content -LiteralPath $configPath -Raw
    $previousTrigger = $taskStore['WinBox-AutoTheme-Light']
    $failure.TaskName = 'WinBox-AutoTheme-Dark'
    $switchError = $null
    try { & $location Set -City '西安' | Out-Null }
    catch { $switchError = $_.Exception.Message }
    if ($switchError -notlike '*previous configuration and tasks were restored*' -or
        (Get-Content -LiteralPath $configPath -Raw) -cne $previousConfig -or
        $taskStore['WinBox-AutoTheme-Light'] -ne $previousTrigger) {
        throw 'Expected a failed update to restore both the previous config and triggers.'
    }

    # Stub only the Windows location provider. Exercise Auto, cache resolution and task creation.
    Add-Content -LiteralPath (Join-Path $autoTheme 'WindowsLocation.ps1') -Value @'
function Update-AutoThemeLocation {
    param([hashtable] $Config, [switch] $AllowPrompt)
    if (-not $AllowPrompt) { throw 'Auto should use the foreground permission path.' }
    $directory = Join-Path $PSScriptRoot '.location'
    $null = New-Item -ItemType Directory -Path $directory -Force
    Save-AutoThemeLocationState -Directory $directory -State @{
        Status = 'Located'
        Fix = @{
            Latitude = 31.23
            Longitude = 121.47
            TimeZoneId = 'China Standard Time'
            AccuracyMeters = 100
            FixUtc = [datetime]::UtcNow.ToString('o')
            Source = 'WiFi'
        }
    }
    'Located'
}
'@
    $autoOutput = & $location Auto
    if (-not ($autoOutput -like 'Effective location: Near 上海*Windows location*')) {
        throw 'Auto should report the nearest city and the Windows location source.'
    }
    $local = Import-PowerShellDataFile -LiteralPath $configPath
    if ($local.ContainsKey('City') -or $local.ContainsKey('TimeZoneId') -or $local.SunsetOffsetMinutes -ne 15) {
        throw 'Auto should clear the fixed location and preserve the offset.'
    }
    . (Join-Path $autoTheme 'Solar.ps1')
    $resolved = Get-AutoThemeConfig
    if ($resolved.LocationSource -ne 'Windows' -or $resolved.Longitude -ne 121.47 -or
        -not (Test-AutoThemeLocationSchedule -Config $resolved)) {
        throw 'The installer should resolve and apply the Windows location.'
    }
    $state = Get-AutoThemeLocationState
    Save-AutoThemeLocationState -Directory (Join-Path $autoTheme '.location') -State @{ Status = 'PermissionUnavailable'; Fix = $state.Fix }
    $resolved = Get-AutoThemeConfig
    if ($resolved.LocationSource -ne 'Cached' -or $resolved.Longitude -ne 121.47) { throw 'Location failure should preserve the last fix.' }
    if ((Get-AutoThemeLocationLabel -Config $resolved) -notlike 'Near 上海*last known location*') {
        throw 'The location label should distinguish a cached fix.'
    }
    $unmatched = @{ Latitude = 28.23; Longitude = 112.94; LocationMode = 'Auto'; LocationSource = 'Windows' }
    if ((Get-AutoThemeLocationLabel -Config $unmatched) -ne '28.23, 112.94 (Windows location)') {
        throw 'A position far from the catalog should display coordinates.'
    }
    $nearXian = @{ Latitude = 34.23; Longitude = 108.91; LocationMode = 'Auto'; LocationSource = 'Windows' }
    if ((Get-AutoThemeLocationLabel -Config $nearXian) -ne 'Near 西安 (about 13 km from preset, Windows location)') {
        throw 'The location label should report the distance to the nearest city.'
    }
    if ((Get-AutoThemeLocationLabel -Config @{ City = 'Xian'; LocationSource = 'Default' }) -ne '西安 (default fallback)') {
        throw 'The fallback label should name the city and identify it as a fallback.'
    }
    & $location Set -City '西安' | Out-Null
    $resolved = Get-AutoThemeConfig
    if ($resolved.LocationMode -ne 'Manual' -or $resolved.City -ne 'Xian') { throw 'An explicit city must override the automatic cache.' }
    'Location checks passed.'
}
finally {
    Remove-Item -LiteralPath $testRoot.FullName -Recurse
}

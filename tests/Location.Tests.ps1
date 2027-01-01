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
    $themeScript = Join-Path $autoTheme 'AutoTheme.ps1'
    $themeSuccess = 'param($Mode,[switch]$PassThru) if ($PassThru) { "Light" }; exit 0'
    Set-Content -LiteralPath $themeScript -Value $themeSuccess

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
    $setOutput = & $location Set -City '成都'
    if (-not ($setOutput -match '^  (当前主题\s+已同步为浅色|Current theme\s+Synchronized to light)$')) {
        throw 'A successful switch should report the synchronized theme.'
    }
    if ($setOutput -match '\[OK\]|WinBox-AutoTheme-Dark') { throw 'Default output must omit individual task names.' }
    $config = Import-PowerShellDataFile -LiteralPath $configPath
    if ($config.City -ne '成都' -or $config.ContainsKey('Latitude') -or $config.ContainsKey('Longitude') -or
        $config.SunsetOffsetMinutes -ne 15 -or $taskStore.Count -ne 5) {
        throw 'Set should save the city and preserve offsets while registering all tasks.'
    }
    $chengduTrigger = $taskStore['WinBox-AutoTheme-Dark']
    $verboseOutput = & $location Set -City 'Shanghai' -Verbose 4>&1
    if (-not ($verboseOutput | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and
        $_.Message -like '*WinBox-AutoTheme-Dark*' })) {
        throw 'Verbose output should include the registered task names.'
    }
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
    if ($switchError -notmatch '(previous configuration and tasks were restored|已恢复之前的地点配置和计划任务)' -or
        $switchError -notmatch '(Update scheduled tasks|更新计划任务)' -or
        (Get-Content -LiteralPath $configPath -Raw) -cne $previousConfig -or
        $taskStore['WinBox-AutoTheme-Light'] -ne $previousTrigger) {
        throw 'Expected a failed update to restore both the previous config and triggers.'
    }
    Set-Content -LiteralPath $themeScript -Value 'param($Mode,[switch]$PassThru) throw "Test theme synchronization failure"'
    $syncOutput = @()
    $syncError = $null
    try { & $location Set -City '西安' | ForEach-Object { $syncOutput += $_ } }
    catch { $syncError = $_.Exception.Message }
    finally { Set-Content -LiteralPath $themeScript -Value $themeSuccess }
    if ($syncError -notmatch '(Synchronize the current theme|同步当前主题)' -or
        $syncOutput -match '\[(DONE|完成)\]' -or (Get-Content -LiteralPath $configPath -Raw) -cne $previousConfig) {
        throw 'A failed theme sync should identify the failed step and restore the previous config.'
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
    if (-not ($autoOutput -match '^  (生效地点\s+上海附近|Location\s+Near 上海)') -or
        -not ($autoOutput -match '^  (定位来源\s+Windows 自动定位|Source\s+Windows location)')) {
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
    $statusOutput = & $location Status
    $detailsOutput = & $location Status -Details
    if ($statusOutput -match '31\.23, 121\.47|\b100 m\b' -or -not ($detailsOutput -match '\b100 m\b') -or
        -not ($detailsOutput -match '\bUTC$') -or (($statusOutput + $detailsOutput) -join "`n").Contains([char]27)) {
        throw 'The detail view should contain the diagnostic data and pipeline output should remain plain text.'
    }
    Save-AutoThemeLocationState -Directory (Join-Path $autoTheme '.location') -State @{ Status = 'PermissionUnavailable'; Fix = $state.Fix }
    $resolved = Get-AutoThemeConfig
    if ($resolved.LocationSource -ne 'Cached' -or $resolved.Longitude -ne 121.47) { throw 'Location failure should preserve the last fix.' }
    if (-not ((& $location Status) -match '\[(提示|NOTE)\].*(沿用上次有效位置|Using the last known location)')) {
        throw 'The cached location should include a visible notice.'
    }
    Save-AutoThemeLocationState -Directory (Join-Path $autoTheme '.location') -State @{ Status = 'Timeout'; Fix = $null }
    if (-not ((& $location Status) -match '\[(提示|NOTE)\].*(暂用默认地点|Using the default location)')) {
        throw 'The fallback location should include a visible notice.'
    }
    Save-AutoThemeLocationState -Directory (Join-Path $autoTheme '.location') -State @{ Status = 'PermissionUnavailable'; Fix = $state.Fix }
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

. (Join-Path $PSScriptRoot 'CityCatalog.ps1')
. (Join-Path $PSScriptRoot 'WindowsLocation.ps1')

function Get-SunriseSunset {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [datetime] $Date,
        [Parameter(Mandatory)]
        [ValidateRange(-90, 90)]
        [double] $Latitude,
        [Parameter(Mandatory)]
        [ValidateRange(-180, 180)]
        [double] $Longitude,
        [Parameter()]
        [string] $TimeZoneId = [TimeZoneInfo]::Local.Id
    )

    try {
        $timeZone = [TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
    }
    catch {
        throw "Unknown Windows time zone '$TimeZoneId'. Use a Windows time zone ID (for example, 'China Standard Time')."
    }

    $localDate = $Date.Date
    $localNoon = [datetime]::SpecifyKind($localDate.AddHours(12), [DateTimeKind]::Unspecified)
    $utcAnchor = [TimeZoneInfo]::ConvertTimeToUtc($localNoon, $timeZone)
    $daysInYear = 365.0
    if ([datetime]::IsLeapYear($localDate.Year)) { $daysInYear = 366.0 }
    $gamma = 2.0 * [math]::PI / $daysInYear * ($utcAnchor.DayOfYear - 1 + (($utcAnchor.Hour + ($utcAnchor.Minute / 60.0)) - 12.0) / 24.0)

    $equationOfTime = 229.18 * (
        0.000075 +
        0.001868 * [math]::Cos($gamma) -
        0.032077 * [math]::Sin($gamma) -
        0.014615 * [math]::Cos(2.0 * $gamma) -
        0.040849 * [math]::Sin(2.0 * $gamma)
    )
    $declination = (
        0.006918 -
        0.399912 * [math]::Cos($gamma) +
        0.070257 * [math]::Sin($gamma) -
        0.006758 * [math]::Cos(2.0 * $gamma) +
        0.000907 * [math]::Sin(2.0 * $gamma) -
        0.002697 * [math]::Cos(3.0 * $gamma) +
        0.001480 * [math]::Sin(3.0 * $gamma)
    )

    $latitudeRadians = $Latitude * [math]::PI / 180.0
    $zenithRadians = 90.833 * [math]::PI / 180.0
    $denominator = [math]::Cos($latitudeRadians) * [math]::Cos($declination)
    if ([math]::Abs($denominator) -lt 1e-12) {
        throw "Sunrise or sunset is not defined for latitude $Latitude on $($localDate.ToString('yyyy-MM-dd'))."
    }

    $cosHourAngle = ([math]::Cos($zenithRadians) / $denominator) - ([math]::Tan($latitudeRadians) * [math]::Tan($declination))
    if ($cosHourAngle -lt -1.0 -or $cosHourAngle -gt 1.0) {
        throw "The sun does not rise and set on $($localDate.ToString('yyyy-MM-dd')) at latitude $Latitude (polar day or night)."
    }

    $hourAngleDegrees = [math]::Acos($cosHourAngle) * 180.0 / [math]::PI
    $sunriseUtcMinutes = 720.0 - (4.0 * ($Longitude + $hourAngleDegrees)) - $equationOfTime
    $sunsetUtcMinutes = 720.0 - (4.0 * ($Longitude - $hourAngleDegrees)) - $equationOfTime

    $utcMidnight = [datetime]::SpecifyKind($localDate, [DateTimeKind]::Utc)
    $sunriseUtc = $utcMidnight.AddMinutes($sunriseUtcMinutes)
    $sunsetUtc = $utcMidnight.AddMinutes($sunsetUtcMinutes)
    $sunriseLocal = [TimeZoneInfo]::ConvertTimeFromUtc($sunriseUtc, $timeZone)
    $sunsetLocal = [TimeZoneInfo]::ConvertTimeFromUtc($sunsetUtc, $timeZone)

    if ($sunriseLocal.Date -ne $localDate -or $sunsetLocal.Date -ne $localDate) {
        throw "The configured time zone '$TimeZoneId' does not place both solar events on $($localDate.ToString('yyyy-MM-dd')). Check that the coordinates and time zone describe the same region."
    }

    [pscustomobject]@{
        Date = $localDate
        Sunrise = $sunriseLocal
        Sunset = $sunsetLocal
    }
}

function Get-AutoThemeConfig {
    [CmdletBinding()]
    param(
        [string] $ConfigPath = (Join-Path $PSScriptRoot 'Config.psd1'),
        [string] $LocalConfigPath = (Join-Path $PSScriptRoot 'Config.local.psd1')
    )

    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        throw "Configuration file not found: $ConfigPath"
    }
    $config = Import-PowerShellDataFile -LiteralPath $ConfigPath

    $localConfig = @{}
    if (Test-Path -LiteralPath $LocalConfigPath -PathType Leaf) {
        $localConfig = Import-PowerShellDataFile -LiteralPath $LocalConfigPath
    }

    $hasLocalCity = $localConfig.ContainsKey('City')
    if ($hasLocalCity -and ($localConfig.ContainsKey('Latitude') -or $localConfig.ContainsKey('Longitude'))) {
        throw 'In Config.local.psd1, select City or set custom coordinates. Remove the other location settings.'
    }
    if ($hasLocalCity -or $config.ContainsKey('City')) {
        $cities = Get-AutoThemeCityCatalog
        $city = if ($hasLocalCity) { $localConfig.City } else { $config.City }
        $preset = if ($city -is [string]) { Find-AutoThemeCity -Catalog $cities -Name $city }
        if (-not $preset) {
            $availableCities = ($cities.Keys | Sort-Object) -join ', '
            throw "Unknown city preset '$city'. Available presets: $availableCities."
        }
        $config.Latitude = $preset.Latitude
        $config.Longitude = $preset.Longitude
        if ($hasLocalCity) { $config.TimeZoneId = $preset.TimeZoneId }
    }

    foreach ($key in $localConfig.Keys) {
        $config[$key] = $localConfig[$key]
    }

    $config.LocationMode = Get-AutoThemeLocationMode -LocalConfig $localConfig
    $config.LocationSource = 'Manual'
    if ($config.LocationMode -eq 'Auto') {
        $config.LocationSource = 'Default'
        $state = Get-AutoThemeLocationState
        $config.LocationStatus = $state.Status
        $config.LocationAttemptUtc = $state.LastAttemptUtc
        if ($state.Fix -and $state.Fix.Latitude -is [ValueType] -and $state.Fix.Longitude -is [ValueType] -and
            -not [double]::IsNaN($state.Fix.Latitude) -and [math]::Abs($state.Fix.Latitude) -le 90 -and
            -not [double]::IsNaN($state.Fix.Longitude) -and [math]::Abs($state.Fix.Longitude) -le 180) {
            $candidate = $config.Clone()
            foreach ($key in @('Latitude', 'Longitude', 'TimeZoneId')) { $candidate[$key] = $state.Fix.$key }
            try {
                $null = Get-AutoThemeSolarTimes -Config $candidate
                $config = $candidate
                $config.Remove('City')
                $config.LocationSource = if ($state.Status -eq 'Located') { 'Windows' } else { 'Cached' }
                $config.LocationFixUtc = $state.Fix.FixUtc
                $config.LocationAccuracyMeters = $state.Fix.AccuracyMeters
                $config.LocationProvider = $state.Fix.Source
            }
            catch {
                $config.LocationStatus = 'UnsupportedPosition'
            }
        }
    }

    foreach ($key in @('Latitude', 'Longitude', 'TimeZoneId', 'SunriseOffsetMinutes', 'SunsetOffsetMinutes')) {
        if (-not $config.ContainsKey($key)) {
            throw "Missing configuration value '$key'."
        }
    }
    if ($config.Latitude -isnot [ValueType] -or [double]$config.Latitude -lt -90 -or [double]$config.Latitude -gt 90) {
        throw 'Latitude must be a number from -90 through 90.'
    }
    if ($config.Longitude -isnot [ValueType] -or [double]$config.Longitude -lt -180 -or [double]$config.Longitude -gt 180) {
        throw 'Longitude must be a number from -180 through 180.'
    }
    foreach ($key in @('SunriseOffsetMinutes', 'SunsetOffsetMinutes')) {
        if ($config[$key] -isnot [ValueType] -or [double]$config[$key] -lt -180 -or [double]$config[$key] -gt 180) {
            throw "$key must be a number from -180 through 180."
        }
    }
    if ($config.TimeZoneId -isnot [string] -or [string]::IsNullOrWhiteSpace($config.TimeZoneId)) {
        throw 'TimeZoneId must be a Windows time zone ID.'
    }

    $null = Get-AutoThemeSolarTimes -Config $config
    return $config
}

function Get-AutoThemeSolarTimes {
    param([Parameter(Mandatory)][hashtable] $Config)

    $now = Get-ConfiguredLocalNow -TimeZoneId $Config.TimeZoneId
    $events = Get-SunriseSunset -Date $now -Latitude $Config.Latitude -Longitude $Config.Longitude -TimeZoneId $Config.TimeZoneId
    $effectiveSunrise = $events.Sunrise.AddMinutes([double]$config.SunriseOffsetMinutes)
    $effectiveSunset = $events.Sunset.AddMinutes([double]$config.SunsetOffsetMinutes)
    if ($effectiveSunrise.Date -ne $events.Date -or $effectiveSunset.Date -ne $events.Date -or $effectiveSunrise -ge $effectiveSunset) {
        throw 'Offsets must leave sunrise and sunset in the same local day, with sunrise earlier than sunset.'
    }

    [pscustomobject]@{ Now = $now; Sunrise = $effectiveSunrise; Sunset = $effectiveSunset }
}

function Get-ExpectedTheme {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][datetime] $Now,
        [Parameter(Mandatory)][datetime] $Sunrise,
        [Parameter(Mandatory)][datetime] $Sunset
    )
    if ($Now -ge $Sunrise -and $Now -lt $Sunset) { return 'Light' }
    return 'Dark'
}

function Get-ConfiguredLocalNow {
    param([Parameter(Mandatory)][string] $TimeZoneId)
    $timeZone = [TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
    [TimeZoneInfo]::ConvertTimeFromUtc([datetime]::UtcNow, $timeZone)
}

if ($MyInvocation.InvocationName -ne '.') {
    $config = Get-AutoThemeConfig
    $today = Get-ConfiguredLocalNow -TimeZoneId $config.TimeZoneId
    $result = Get-SunriseSunset -Date $today -Latitude $config.Latitude -Longitude $config.Longitude -TimeZoneId $config.TimeZoneId
    'Date: {0:yyyy-MM-dd}' -f $result.Date
    'Sunrise: {0:HH:mm}' -f $result.Sunrise
    'Sunset: {0:HH:mm}' -f $result.Sunset
}

function Find-AutoThemeCity {
    param([hashtable] $Catalog, [string] $Name)

    if ($Catalog.ContainsKey($Name)) { return $Catalog[$Name] }
    foreach ($city in $Catalog.Values) {
        if ($city.Name -eq $Name) { return $city }
    }
}

function Get-AutoThemeCityCatalog {
    $catalog = @{}
    $builtIn = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Locations.psd1')
    foreach ($key in $builtIn.Keys) {
        $catalog[$key] = [pscustomobject]@{
            Key = $key
            Name = $builtIn[$key].Name
            Latitude = $builtIn[$key].Latitude
            Longitude = $builtIn[$key].Longitude
            TimeZoneId = 'China Standard Time'
            Source = 'Built-in'
        }
    }

    $localPath = Join-Path $PSScriptRoot 'Locations.local.json'
    if (Test-Path -LiteralPath $localPath -PathType Leaf) {
        $entries = Get-Content -LiteralPath $localPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($entry in $entries) {
            if ($entry.Name -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.Name) -or
                $entry.Latitude -isnot [ValueType] -or $entry.Longitude -isnot [ValueType] -or
                $entry.TimeZoneId -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.TimeZoneId)) {
                throw 'Invalid city entry in Locations.local.json.'
            }
            if (Find-AutoThemeCity -Catalog $catalog -Name $entry.Name) {
                throw "Duplicate city name '$($entry.Name)' in Locations.local.json."
            }
            $catalog[$entry.Name] = [pscustomobject]@{
                Key = $entry.Name
                Name = $entry.Name
                Latitude = $entry.Latitude
                Longitude = $entry.Longitude
                TimeZoneId = $entry.TimeZoneId
                Source = 'Local'
            }
        }
    }
    return $catalog
}

function Get-AutoThemeLocationLabel {
    param([Parameter(Mandatory)][hashtable] $Config, [switch] $NameOnly)

    try { $catalog = Get-AutoThemeCityCatalog }
    catch { $catalog = @{} }

    if ($Config.City) {
        $city = Find-AutoThemeCity -Catalog $catalog -Name $Config.City
        $name = if ($city) { $city.Name } else { $Config.City }
        if ($NameOnly) { return $name }
        if ($Config.LocationSource -eq 'Default') { return "$name (default fallback)" }
        return "$name (fixed city)"
    }

    $coordinates = [string]::Format([Globalization.CultureInfo]::InvariantCulture,
        '{0:0.00}, {1:0.00}', $Config.Latitude, $Config.Longitude)
    $source = switch ($Config.LocationSource) {
        'Windows' { 'Windows location' }
        'Cached' { 'last known location' }
        default { 'custom coordinates' }
    }
    if ($Config.LocationMode -eq 'Auto') {
        # Report nearby catalog entries as estimates, without guessing administrative boundaries.
        $radians = [math]::PI / 180
        $latitude = $Config.Latitude * $radians
        $nearest = $null
        $nearestKm = 50.0
        foreach ($city in ($catalog.Values | Sort-Object Key)) {
            $cityLatitude = $city.Latitude * $radians
            $latHalf = [math]::Sin(($cityLatitude - $latitude) / 2)
            $lonHalf = [math]::Sin(($city.Longitude - $Config.Longitude) * $radians / 2)
            $a = $latHalf * $latHalf + [math]::Cos($latitude) * [math]::Cos($cityLatitude) * $lonHalf * $lonHalf
            $distanceKm = 12742 * [math]::Asin([math]::Sqrt([math]::Max(0.0, [math]::Min(1.0, $a))))
            if ($distanceKm -le $nearestKm) {
                $nearest = $city
                $nearestKm = $distanceKm
            }
        }
        if ($nearest) {
            if ($NameOnly) {
                if ((Get-Culture).Name -like 'zh*') { return ('{0}附近（距预设约 {1:0} 公里）' -f $nearest.Name, $nearestKm) }
                return 'Near {0} (about {1:0} km from preset)' -f $nearest.Name, $nearestKm
            }
            return 'Near {0} (about {1:0} km from preset, {2})' -f $nearest.Name, $nearestKm, $source
        }
    }
    if ($NameOnly) { return $coordinates }
    return "$coordinates ($source)"
}

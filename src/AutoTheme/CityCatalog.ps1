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

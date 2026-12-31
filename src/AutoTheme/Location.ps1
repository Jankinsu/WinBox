[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('List', 'Add', 'Set')]
    [string] $Action,

    [ValidateNotNullOrEmpty()]
    [string] $City,

    [ValidateRange(-90, 90)]
    [double] $Latitude,

    [ValidateRange(-180, 180)]
    [double] $Longitude,

    [ValidateNotNullOrEmpty()]
    [string] $TimeZoneId = 'China Standard Time'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Solar.ps1')

function New-CityConfigText {
    param([string] $Text, [string] $CityKey)

    # Edit only the location entries, preserving offsets, comments and other settings.
    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$parseErrors)
    $table = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $false)
    if ($parseErrors.Count -or -not $table -or $table.Extent.Text -notmatch '^@\{') {
        throw 'Config.local.psd1 must contain a PowerShell data hashtable.'
    }

    $escapedKey = $CityKey.Replace("'", "''")
    foreach ($quote in @([char]0x2018, [char]0x2019, [char]0x201a, [char]0x201b)) {
        $escapedKey = $escapedKey.Replace([string]$quote, "$quote$quote")
    }
    $hasCity = $false
    foreach ($pair in ($table.KeyValuePairs | Sort-Object { $_.Item1.Extent.StartOffset } -Descending)) {
        $key = $pair.Item1.SafeGetValue()
        $end = $pair.Item2.Extent.EndOffset
        if ($key -eq 'City') {
            $start = $pair.Item2.Extent.StartOffset
            $Text = $Text.Remove($start, $end - $start).Insert($start, "'$escapedKey'")
            $hasCity = $true
        }
        elseif ($key -in @('Latitude', 'Longitude', 'TimeZoneId')) {
            $start = $pair.Item1.Extent.StartOffset
            $separator = [regex]::Match($Text.Substring($end), '^[ \t]*;')
            $Text = $Text.Remove($start, $end - $start + $separator.Length)
        }
    }
    if ($hasCity) { return $Text }
    $Text.Insert($table.Extent.StartOffset + 2, "`r`n    City = '$escapedKey'`r`n")
}

function Set-LocationFile {
    param([string] $StagedPath, [string] $Destination)

    if ([IO.File]::Exists($Destination)) {
        [IO.File]::Replace($StagedPath, $Destination, [NullString]::Value, $true)
    }
    else {
        [IO.File]::Move($StagedPath, $Destination)
    }
}

if ($Action -eq 'List') {
    if ($City -or $PSBoundParameters.ContainsKey('Latitude') -or $PSBoundParameters.ContainsKey('Longitude') -or
        $PSBoundParameters.ContainsKey('TimeZoneId')) { throw 'List takes no location arguments.' }
    (Get-AutoThemeCityCatalog).Values | Sort-Object Key | Select-Object Key, Name, Latitude, Longitude
    return
}

$City = ([string]$City).Trim()
if ([string]::IsNullOrWhiteSpace($City) -or $City -match '[\x00-\x1f\x7f]') {
    throw 'Enter a city name with -City.'
}

# Serialize writes from separate Location.ps1 processes in the same checkout.
$hasher = [Security.Cryptography.SHA256]::Create()
try {
    $pathBytes = [Text.Encoding]::UTF8.GetBytes($PSScriptRoot.ToUpperInvariant())
    $lockId = [BitConverter]::ToString($hasher.ComputeHash($pathBytes)).Replace('-', '')
}
finally {
    $hasher.Dispose()
}
$mutex = [Threading.Mutex]::new($false, "WinBox-AutoTheme-Location-$lockId")
$ownsMutex = $false
$stagedPath = $null
try {
    try { $ownsMutex = $mutex.WaitOne([TimeSpan]::FromSeconds(30)) }
    catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
    if (-not $ownsMutex) { throw 'Another location change is in progress. Try again shortly.' }

    $catalog = Get-AutoThemeCityCatalog
    $selected = Find-AutoThemeCity -Catalog $catalog -Name $City
    if ($Action -eq 'Add') {
        if (-not $PSBoundParameters.ContainsKey('Latitude') -or -not $PSBoundParameters.ContainsKey('Longitude') -or
            [double]::IsNaN($Latitude) -or [double]::IsNaN($Longitude)) {
            throw 'Add requires valid -Latitude and -Longitude values.'
        }
        if ($selected) { throw "City '$City' already exists. Run Location.ps1 List to see available names." }
        $null = [TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
        $entries = @($catalog.Values | Where-Object Source -eq 'Local' | Select-Object Name, Latitude, Longitude, TimeZoneId)
        $entries += [pscustomobject]@{ Name = $City; Latitude = $Latitude; Longitude = $Longitude; TimeZoneId = $TimeZoneId }
        $stagedPath = Join-Path $PSScriptRoot "Locations.$([guid]::NewGuid()).tmp"
        ConvertTo-Json -InputObject $entries | Set-Content -LiteralPath $stagedPath -Encoding UTF8
        Set-LocationFile -StagedPath $stagedPath -Destination (Join-Path $PSScriptRoot 'Locations.local.json')
        "Added city: $City"
        return
    }

    if ($PSBoundParameters.ContainsKey('Latitude') -or $PSBoundParameters.ContainsKey('Longitude') -or
        $PSBoundParameters.ContainsKey('TimeZoneId')) { throw 'Set takes only -City. Use Add to save a new city with coordinates.' }
    if (-not $selected) { throw "City '$City' was not found. Run Location.ps1 List to see available names." }

    $configPath = Join-Path $PSScriptRoot 'Config.local.psd1'
    $previousConfig = $null
    $configText = '@{}'
    if (Test-Path -LiteralPath $configPath -PathType Leaf) {
        $previousConfig = [IO.File]::ReadAllBytes($configPath)
        $configText = Get-Content -LiteralPath $configPath -Raw
    }
    $stagedPath = Join-Path $PSScriptRoot "Location.$([guid]::NewGuid()).tmp.psd1"
    $newConfigText = New-CityConfigText -Text $configText -CityKey $selected.Key
    [IO.File]::WriteAllText($stagedPath, $newConfigText, [Text.UTF8Encoding]::new($true))
    $null = Get-AutoThemeConfig -LocalConfigPath $stagedPath

    . (Join-Path $PSScriptRoot '..\Common\TaskScheduler.ps1')
    $taskNames = @(Get-WinBoxTaskNames)
    $previousTasks = @{}
    foreach ($task in (Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -in $taskNames)) {
        $previousTasks[$task.TaskName] = Export-ScheduledTask -TaskPath '\' -TaskName $task.TaskName
    }

    Set-LocationFile -StagedPath $stagedPath -Destination $configPath
    try {
        "Selected city: $($selected.Name) ($($selected.Key))"
        $LASTEXITCODE = 0
        & (Join-Path $PSScriptRoot 'Install.ps1')
        if ($LASTEXITCODE -ne 0) { throw "AutoTheme installation failed (exit code $LASTEXITCODE)." }
    }
    catch {
        $failure = $_
        try {
            if ($null -eq $previousConfig) {
                Remove-Item -LiteralPath $configPath
            }
            else {
                [IO.File]::WriteAllBytes($stagedPath, $previousConfig)
                Set-LocationFile -StagedPath $stagedPath -Destination $configPath
            }
            foreach ($taskName in $taskNames) {
                if ($previousTasks.ContainsKey($taskName)) {
                    Register-ScheduledTask -TaskPath '\' -TaskName $taskName -Xml $previousTasks[$taskName] -Force | Out-Null
                }
                else {
                    $task = Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -eq $taskName
                    if ($task) { Unregister-ScheduledTask -InputObject $task -Confirm:$false }
                }
            }
        }
        catch {
            throw "City change failed: $($failure.Exception.Message) Rollback failed: $($_.Exception.Message). Re-run Location.ps1 Set or Install.ps1 to repair the tasks."
        }
        throw "City change failed. The previous configuration and tasks were restored. $($failure.Exception.Message)"
    }
}
finally {
    if ($stagedPath -and (Test-Path -LiteralPath $stagedPath)) { Remove-Item -LiteralPath $stagedPath }
    if ($ownsMutex) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

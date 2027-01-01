function New-WindowsLocationExecutable {
    param([Parameter(Mandatory)][string] $Path)

    $framework = Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319'
    if (-not (Test-Path -LiteralPath $framework)) {
        $framework = Join-Path $env:windir 'Microsoft.NET\Framework\v4.0.30319'
    }
    $metadata = Join-Path $env:windir 'System32\WinMetadata'
    $references = @(
        (Join-Path $framework 'System.Runtime.dll')
        (Join-Path $framework 'System.Runtime.WindowsRuntime.dll')
        (Join-Path $metadata 'Windows.Devices.winmd')
        (Join-Path $metadata 'Windows.Foundation.winmd')
        (Join-Path $metadata 'Windows.Security.winmd')
        (Join-Path $metadata 'Windows.Perception.winmd')
    ) | ForEach-Object { "/reference:$_" }
    & (Join-Path $framework 'csc.exe') /nologo /target:winexe "/out:$Path" @references (Join-Path $PSScriptRoot 'WindowsLocation.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Could not build the Windows location helper.' }
}

function Get-AutoThemeLocationMode {
    param([hashtable] $LocalConfig)

    if ($LocalConfig.ContainsKey('City') -or $LocalConfig.ContainsKey('Latitude') -or $LocalConfig.ContainsKey('Longitude')) {
        return 'Manual'
    }
    return 'Auto'
}

function Get-AutoThemeLocationState {
    $path = Join-Path $PSScriptRoot '.location\State.json'
    try {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop)
        }
    }
    catch {
        Write-Verbose 'The cached location could not be read.'
    }
}

function Save-AutoThemeLocationState {
    param([hashtable] $State, [string] $Directory)

    $statePath = Join-Path $Directory 'State.json'
    $tempPath = Join-Path $Directory "$([guid]::NewGuid()).tmp"
    try {
        ConvertTo-Json -InputObject $State -Depth 4 | Set-Content -LiteralPath $tempPath -Encoding UTF8
        if ([IO.File]::Exists($statePath)) {
            [IO.File]::Replace($tempPath, $statePath, [NullString]::Value, $true)
        }
        else {
            [IO.File]::Move($tempPath, $statePath)
        }
    }
    finally {
        if ([IO.File]::Exists($tempPath)) { Remove-Item -LiteralPath $tempPath }
    }
}

function Update-AutoThemeLocation {
    param([Parameter(Mandatory)][hashtable] $Config, [switch] $AllowPrompt)

    $directory = Join-Path $PSScriptRoot '.location'
    $path = Join-Path $directory 'WinBoxLocation.exe'
    $resultPath = Join-Path $directory "$([guid]::NewGuid()).tmp"
    $lock = $null
    try {
        $null = New-Item -ItemType Directory -Path $directory -Force
        try {
            $lock = [IO.File]::Open((Join-Path $directory 'Location.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        }
        catch [IO.IOException] {
            return 'Busy'
        }
        $oldState = Get-AutoThemeLocationState
        if (-not $AllowPrompt) {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return 'NeedsSetup' }
            $lastAttempt = [datetimeoffset]::MinValue
            if ([datetimeoffset]::TryParse([string]$oldState.LastAttemptUtc, [ref]$lastAttempt) -and
                $lastAttempt.AddHours(1) -gt [datetimeoffset]::UtcNow) {
                return 'Throttled'
            }
        }
        elseif (-not (Test-Path -LiteralPath $path -PathType Leaf) -or
            (Get-Item -LiteralPath (Join-Path $PSScriptRoot 'WindowsLocation.cs')).LastWriteTimeUtc -gt (Get-Item -LiteralPath $path).LastWriteTimeUtc) {
            $stagedExe = Join-Path $directory "$([guid]::NewGuid()).exe"
            try {
                New-WindowsLocationExecutable -Path $stagedExe | Out-Host
                if ([IO.File]::Exists($path)) { [IO.File]::Replace($stagedExe, $path, [NullString]::Value, $true) }
                else { [IO.File]::Move($stagedExe, $path) }
            }
            finally {
                if ([IO.File]::Exists($stagedExe)) { Remove-Item -LiteralPath $stagedExe }
            }
        }

        $state = @{ LastAttemptUtc = [datetime]::UtcNow.ToString('o'); Status = 'ReadFailed'; Fix = $oldState.Fix }
        Save-AutoThemeLocationState -State $state -Directory $directory
        $mode = if ($AllowPrompt) { 'Foreground' } else { 'Scheduled' }
        $processArgs = @{ FilePath = $path; ArgumentList = ('{0} "{1}" Coordinates' -f $mode, $resultPath); PassThru = $true }
        if (-not $AllowPrompt) { $processArgs.WindowStyle = 'Hidden' }
        $process = Start-Process @processArgs
        $timeoutMs = if ($AllowPrompt) { 120000 } else { 25000 }
        if (-not $process.WaitForExit($timeoutMs)) {
            Stop-Process -InputObject $process -ErrorAction SilentlyContinue
            $state.Status = 'Timeout'
        }
        elseif (Test-Path -LiteralPath $resultPath -PathType Leaf) {
            $result = @{}
            foreach ($line in (Get-Content -LiteralPath $resultPath -Encoding UTF8)) {
                $separator = $line.IndexOf('=')
                if ($separator -gt 0) { $result[$line.Substring(0, $separator)] = $line.Substring($separator + 1) }
            }
            if ($result.Status) { $state.Status = $result.Status }
            if ($process.ExitCode -eq 0 -and $state.Status -eq 'Located') {
                $culture = [Globalization.CultureInfo]::InvariantCulture
                $accuracy = [double]::Parse($result.AccuracyMeters, $culture)
                $fixTime = [datetimeoffset]::Parse($result.FixUtc, $culture)
                if ($accuracy -gt 25000 -or $fixTime.AddMinutes(10) -lt [datetimeoffset]::UtcNow) {
                    $state.Status = 'LowQuality'
                }
                else {
                    $fix = @{
                        Latitude = [math]::Round([double]::Parse($result.Latitude, $culture), 2)
                        Longitude = [math]::Round([double]::Parse($result.Longitude, $culture), 2)
                        AccuracyMeters = $accuracy
                        FixUtc = $fixTime.ToString('o')
                        Source = $result.Source
                        TimeZoneId = [TimeZoneInfo]::Local.Id
                    }
                    try {
                        $candidate = $Config.Clone()
                        foreach ($key in @('Latitude', 'Longitude', 'TimeZoneId')) { $candidate[$key] = $fix[$key] }
                        $null = Get-AutoThemeSolarTimes -Config $candidate
                        $state.Fix = $fix
                    }
                    catch {
                        $state.Status = 'UnsupportedPosition'
                    }
                }
            }
        }
        Save-AutoThemeLocationState -State $state -Directory $directory
        return $state.Status
    }
    catch {
        Write-Verbose ('Windows location unavailable: ' + $_.Exception.GetType().Name)
        return 'ReadFailed'
    }
    finally {
        if ([IO.File]::Exists($resultPath)) { Remove-Item -LiteralPath $resultPath -ErrorAction SilentlyContinue }
        if ($lock) { $lock.Dispose() }
    }
}

function Set-AutoThemeLocationSchedule {
    param([Parameter(Mandatory)][hashtable] $Config)

    $directory = Join-Path $PSScriptRoot '.location'
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { return }
    $signature = Get-AutoThemeLocationScheduleSignature -Config $Config
    Set-Content -LiteralPath (Join-Path $directory 'AppliedSchedule.txt') -Value $signature -Encoding ASCII
}

function Get-AutoThemeLocationScheduleSignature {
    param([Parameter(Mandatory)][hashtable] $Config)

    [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:R}|{1:R}|{2}|{3}|{4}',
        [double]$Config.Latitude, [double]$Config.Longitude, $Config.TimeZoneId,
        $Config.SunriseOffsetMinutes, $Config.SunsetOffsetMinutes)
}

function Test-AutoThemeLocationSchedule {
    param([Parameter(Mandatory)][hashtable] $Config)

    $path = Join-Path $PSScriptRoot '.location\AppliedSchedule.txt'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    try {
        return (Get-Content -LiteralPath $path -Raw -ErrorAction Stop).Trim() -eq
            (Get-AutoThemeLocationScheduleSignature -Config $Config)
    }
    catch { return $false }
}

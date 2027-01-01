function Get-AutoThemeText {
    param([string] $Chinese, [string] $English)
    if ((Get-Culture).Name -like 'zh*') { return $Chinese }
    return $English
}

function Format-AutoThemeAccent {
    param([string] $Text, [ValidateSet('Heading', 'Success', 'Warning')][string] $Tone)

    # Plain text for redirection, hosts without VT, and Windows PowerShell 5.1.
    if ($PSVersionTable.PSVersion.Major -lt 7 -or [Console]::IsOutputRedirected -or (Test-Path Env:NO_COLOR) -or
        $PSStyle.OutputRendering -eq 'PlainText' -or
        (-not $Host.UI.SupportsVirtualTerminal -and $PSStyle.OutputRendering -ne 'Ansi')) {
        return $Text
    }
    $accent = switch ($Tone) {
        'Heading' { $PSStyle.Foreground.BrightCyan }
        'Success' { $PSStyle.Foreground.BrightGreen }
        'Warning' { $PSStyle.Foreground.BrightYellow }
    }
    return "$accent$Text$($PSStyle.Reset)"
}

function Format-AutoThemeRow {
    param([string] $Label, [string] $Value)
    $width = 0
    foreach ($character in $Label.ToCharArray()) {
        $width += if ([int]$character -gt 127) { 2 } else { 1 }
    }
    return '  ' + $Label + (' ' * [math]::Max(2, 17 - $width)) + $Value
}

function Format-AutoThemeTimestamp {
    param($Value)
    if (-not $Value) { return '—' }
    try { return ([datetimeoffset]$Value).UtcDateTime.ToString("yyyy-MM-dd HH:mm:ss 'UTC'") }
    catch { return '—' }
}

function Show-AutoThemeSummary {
    param(
        [Parameter(Mandatory)][hashtable] $Config,
        [Parameter(Mandatory)] $Times,
        [switch] $Details,
        [switch] $Applied,
        [string] $Theme,
        [string] $LocationResult,
        [switch] $LocationCommand
    )

    $name = Get-AutoThemeLocationLabel -Config $Config -NameOnly
    $source = switch ($Config.LocationSource) {
        'Windows' { Get-AutoThemeText 'Windows 自动定位' 'Windows location' }
        'Cached' { Get-AutoThemeText '上次有效定位' 'Last known location' }
        'Default' { Get-AutoThemeText '默认地点' 'Default fallback' }
        default {
            if ($Config.City) { Get-AutoThemeText '固定城市' 'Fixed city' }
            else { Get-AutoThemeText '自定义坐标' 'Custom coordinates' }
        }
    }
    $zone = $Config.TimeZoneId
    if ($zone -eq 'China Standard Time') { $zone = Get-AutoThemeText '中国标准时间' $zone }
    $result = if ($LocationResult) { $LocationResult } else { $Config.LocationStatus }
    $reason = switch -Wildcard ($result) {
        'Permission*' { Get-AutoThemeText '定位权限不可用' 'Location permission unavailable' }
        'Timeout' { Get-AutoThemeText '定位超时' 'Location request timed out' }
        'LowQuality' { Get-AutoThemeText '定位结果过旧或精度不足' 'Location expired or too imprecise' }
        'UnsupportedPosition' { Get-AutoThemeText '此位置无法计算切换时间' 'Unable to calculate times for this location' }
        'ReadFailed' { Get-AutoThemeText '读取 Windows 位置失败' 'Unable to read Windows location' }
        'Busy' { Get-AutoThemeText '已有定位请求在运行' 'A location request is already running' }
        '' { Get-AutoThemeText '尚无有效定位' 'No usable location yet' }
        default { Get-AutoThemeText '本次未取得新定位' 'No new location fix' }
    }

    ''
    Format-AutoThemeAccent 'WinBox · AutoTheme' Heading
    ''
    Format-AutoThemeRow (Get-AutoThemeText '生效地点' 'Location') $name
    Format-AutoThemeRow (Get-AutoThemeText '定位来源' 'Source') $source
    Format-AutoThemeRow (Get-AutoThemeText '时区' 'Time zone') $zone

    if ($Config.LocationSource -in @('Cached', 'Default')) {
        $notice = if ($Config.LocationSource -eq 'Cached') {
            Get-AutoThemeText '沿用上次有效位置' 'Using the last known location'
        }
        else { Get-AutoThemeText '暂用默认地点' 'Using the default location' }
        $prefix = Get-AutoThemeText '[提示]' '[NOTE]'
        $join = Get-AutoThemeText '，' '. '
        Format-AutoThemeAccent "  $prefix $reason$join$notice" Warning
    }
    ''
    Format-AutoThemeAccent (Get-AutoThemeText '  今日切换' '  Today') Heading
    '  {0:HH:mm}  {1}' -f $Times.Sunrise, (Get-AutoThemeText '切换为浅色' 'Switch to light')
    '  {0:HH:mm}  {1}' -f $Times.Sunset, (Get-AutoThemeText '切换为深色' 'Switch to dark')

    if ($Applied) {
        ''
        Format-AutoThemeRow (Get-AutoThemeText '计划任务' 'Scheduled tasks') (Get-AutoThemeText '已更新' 'Updated')
        $themeText = switch ($Theme) {
            'Light' { Get-AutoThemeText '已同步为浅色' 'Synchronized to light' }
            'Dark' { Get-AutoThemeText '已同步为深色' 'Synchronized to dark' }
            default { Get-AutoThemeText '已同步' 'Synchronized' }
        }
        Format-AutoThemeRow (Get-AutoThemeText '当前主题' 'Current theme') $themeText
        $done = if ($LocationCommand) { Get-AutoThemeText '[完成] 地点设置已应用' '[DONE] Location applied' }
            else { Get-AutoThemeText '[完成] AutoTheme 已安装' '[DONE] AutoTheme installed' }
        Format-AutoThemeAccent "  $done" Success
    }

    if ($Details) {
        ''
        Format-AutoThemeAccent (Get-AutoThemeText '  定位详情' '  Location details') Heading
        $coordinates = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.####}, {1:0.####}', $Config.Latitude, $Config.Longitude)
        Format-AutoThemeRow (Get-AutoThemeText '纬度、经度' 'Latitude, lon.') $coordinates
        $accuracy = if ($null -ne $Config.LocationAccuracyMeters) { '{0:0} m' -f $Config.LocationAccuracyMeters } else { '—' }
        Format-AutoThemeRow (Get-AutoThemeText '定位精度' 'Accuracy') $accuracy
        Format-AutoThemeRow (Get-AutoThemeText '定位方式' 'Provider') $(if ($Config.LocationProvider) { $Config.LocationProvider } else { '—' })
        Format-AutoThemeRow (Get-AutoThemeText '尝试结果' 'Last result') $(if ($result) { $result } else { '—' })
        Format-AutoThemeRow (Get-AutoThemeText '上次尝试' 'Last attempt') (Format-AutoThemeTimestamp $Config.LocationAttemptUtc)
        Format-AutoThemeRow (Get-AutoThemeText '上次成功' 'Last fix') (Format-AutoThemeTimestamp $Config.LocationFixUtc)
    }
    ''
}

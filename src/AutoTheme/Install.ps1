[CmdletBinding()]
param([switch] $RequestLocation, [switch] $LocationCommand)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Solar.ps1')
. (Join-Path $PSScriptRoot 'Presentation.ps1')
. (Join-Path $PSScriptRoot '..\Common\TaskScheduler.ps1')

$step = Get-AutoThemeText '读取地点设置' 'Read location settings'
$hint = Get-AutoThemeText '检查本地地点配置。' 'Check the local location configuration.'
try {
    $config = Get-AutoThemeConfig
    if ($config.LocationMode -eq 'Auto' -and ($RequestLocation -or
        -not (Test-Path -LiteralPath (Join-Path $PSScriptRoot '.location\WinBoxLocation.exe') -PathType Leaf) -or
        -not (Get-AutoThemeLocationState))) {
        Get-AutoThemeText '正在请求 Windows 定位…' 'Requesting Windows location...'
        $locationResult = Update-AutoThemeLocation -Config $config -AllowPrompt
        Write-Verbose "Location result: $locationResult"
        $config = Get-AutoThemeConfig
    }
    $times = Get-AutoThemeSolarTimes -Config $config

    $step = Get-AutoThemeText '更新计划任务' 'Update scheduled tasks'
    $hint = Get-AutoThemeText '检查任务计划程序，然后重试当前命令。' 'Check Task Scheduler, then retry this command.'
    $refreshAction = New-AutoThemeAction -ScriptArguments @('-Mode', 'Refresh')
    $refreshAt = (Get-Date).Date.AddMinutes(5)
    Register-AutoThemeTask -Name 'WinBox-AutoTheme-Refresh' -Action $refreshAction -Trigger (New-ScheduledTaskTrigger -Daily -At $refreshAt) -StartWhenAvailable | ForEach-Object { Write-Verbose $_ }
    Update-AutoThemeSolarTasks -Config $config | ForEach-Object { Write-Verbose $_ }
    if ($config.LocationMode -eq 'Auto') { Set-AutoThemeLocationSchedule -Config $config }
    Register-AutoThemeLogonSyncTask | ForEach-Object { Write-Verbose $_ }
    Register-AutoThemeResumeTask | ForEach-Object { Write-Verbose $_ }

    $step = Get-AutoThemeText '同步当前主题' 'Synchronize the current theme'
    $hint = Get-AutoThemeText '请在当前 Windows 用户会话中重试。' 'Retry from the current Windows user session.'
    $LASTEXITCODE = 0
    $theme = & (Join-Path $PSScriptRoot 'AutoTheme.ps1') -Mode Sync -PassThru
    if ($LASTEXITCODE -ne 0) { throw "Theme synchronization failed (exit code $LASTEXITCODE)." }
    Show-AutoThemeSummary -Config $config -Times $times -Applied -Theme $theme -LocationResult $locationResult -LocationCommand:$LocationCommand
}
catch {
    $prefix = Get-AutoThemeText '[失败]' '[FAILED]'
    $message = "$prefix $step. $($_.Exception.Message) $hint"
    if ($LocationCommand) { throw $message }
    Write-Error $message -ErrorAction Continue
    exit 1
}

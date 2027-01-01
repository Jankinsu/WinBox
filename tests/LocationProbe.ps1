[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('Foreground', 'Scheduled', 'TaskWorker')]
    [string] $Mode
)

$ErrorActionPreference = 'Stop'
$probeDirectory = Join-Path $PSScriptRoot '.location-probe'
$helperDirectory = Join-Path $PSScriptRoot '..\src\AutoTheme\.location'
$probePath = Join-Path $helperDirectory 'WinBoxLocation.exe'
$resultPath = Join-Path $probeDirectory "$Mode.txt"
. (Join-Path $PSScriptRoot '..\src\AutoTheme\WindowsLocation.ps1')

if ($Mode -eq 'TaskWorker') {
    $process = Start-Process -FilePath $probePath -ArgumentList ('Scheduled "{0}" Diagnostics' -f (Join-Path $probeDirectory 'Scheduled.txt')) -PassThru -Wait -WindowStyle Hidden
    exit $process.ExitCode
}

$null = New-Item -ItemType Directory -Path $probeDirectory -Force
if (Test-Path -LiteralPath $resultPath) { Remove-Item -LiteralPath $resultPath }

if ($Mode -eq 'Foreground') {
    $null = New-Item -ItemType Directory -Path $helperDirectory -Force
    if (-not (Test-Path -LiteralPath $probePath)) { New-WindowsLocationExecutable -Path $probePath }

    $process = Start-Process -FilePath $probePath -ArgumentList ('Foreground "{0}" Diagnostics' -f $resultPath) -PassThru -Wait
    if (-not (Test-Path -LiteralPath $resultPath)) { throw "Foreground probe was closed before returning a result (exit $($process.ExitCode))." }
    Get-Content -LiteralPath $resultPath
    exit $process.ExitCode
}

$foregroundResult = Join-Path $probeDirectory 'Foreground.txt'
if (-not (Test-Path -LiteralPath $probePath) -or -not (Test-Path -LiteralPath $foregroundResult) -or
    -not (Select-String -LiteralPath $foregroundResult -Pattern '^Status=Located$' -Quiet)) {
    throw 'Run the Foreground probe successfully before testing Task Scheduler.'
}

. (Join-Path $PSScriptRoot '..\src\Common\TaskScheduler.ps1')
$taskName = "WinBox-LocationProbe-$([guid]::NewGuid())"
$arguments = New-AutoThemeHiddenLauncherArguments -EnginePath (Get-AutoThemePowerShellPath) -ScriptPath $PSCommandPath -ScriptArguments @('-Mode', 'TaskWorker')
$action = New-ScheduledTaskAction -Execute (Get-AutoThemeWScriptPath) -Argument $arguments
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1)
$registered = $false
try {
    Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings | Out-Null
    $registered = $true
    $before = (Get-ScheduledTaskInfo -TaskName $taskName).LastRunTime
    Start-ScheduledTask -TaskName $taskName
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Milliseconds 500
        $info = Get-ScheduledTaskInfo -TaskName $taskName
        $task = Get-ScheduledTask -TaskName $taskName
    } until (($info.LastRunTime -ne $before -and $task.State -notin @('Running', 'Queued')) -or $timer.Elapsed.TotalSeconds -ge 45)

    if ($info.LastRunTime -eq $before -or $task.State -in @('Running', 'Queued')) { throw 'The temporary task did not finish within 45 seconds.' }
    "TaskResult=0x{0:X8}" -f $info.LastTaskResult
    if (Test-Path -LiteralPath $resultPath) { Get-Content -LiteralPath $resultPath }
    if ($info.LastTaskResult -ne 0 -or -not (Test-Path -LiteralPath $resultPath) -or
        -not (Select-String -LiteralPath $resultPath -Pattern '^Status=Located$' -Quiet)) { exit 1 }
}
finally {
    if ($registered) {
        $probeTask = Get-ScheduledTask -TaskName $taskName
        if ($probeTask.State -in @('Running', 'Queued')) { Stop-ScheduledTask -InputObject $probeTask }
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    }
}

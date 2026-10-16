function Get-WinBoxTaskNames {
    @(
        'WinBox-AutoTheme-Refresh',
        'WinBox-AutoTheme-Light',
        'WinBox-AutoTheme-Dark',
        'WinBox-AutoTheme-Sync',
        'WinBox-AutoTheme-ResumeSync'
    )
}

function Get-AutoThemePowerShellPath {
    $pwsh = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    if ($pwsh) { return $pwsh.Source }
    $powershell = Get-Command powershell.exe -ErrorAction SilentlyContinue
    if ($powershell) { return $powershell.Source }
    throw 'Neither pwsh.exe nor powershell.exe was found.'
}

function Get-AutoThemeWScriptPath {
    $wscript = Get-Command wscript.exe -ErrorAction SilentlyContinue
    if ($wscript) { return $wscript.Source }
    throw 'wscript.exe was not found. WinBox requires Windows Script Host to start scheduled PowerShell tasks without showing a console window.'
}

function Format-AutoThemeArgument {
    param([Parameter(Mandatory)][string] $Value)
    '"{0}"' -f $Value
}

function New-AutoThemeHiddenLauncherArguments {
    param(
        [Parameter(Mandatory)][string] $EnginePath,
        [Parameter(Mandatory)][string] $ScriptPath,
        [Parameter(Mandatory)][string[]] $ScriptArguments,
        [string] $LauncherPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'RunHidden.vbs'))
    )

    $arguments = @(
        '//B'
        '//NoLogo'
        (Format-AutoThemeArgument ([System.IO.Path]::GetFullPath($LauncherPath)))
        (Format-AutoThemeArgument $EnginePath)
        (Format-AutoThemeArgument $ScriptPath)
    )
    $arguments += @($ScriptArguments | ForEach-Object { Format-AutoThemeArgument ([string]$_) })
    $arguments -join ' '
}

function New-AutoThemeAction {
    param([string[]] $ScriptArguments)
    $scriptPath = Join-Path $PSScriptRoot '..\AutoTheme\AutoTheme.ps1'
    $engine = Get-AutoThemePowerShellPath
    $wscript = Get-AutoThemeWScriptPath
    $scriptPath = [System.IO.Path]::GetFullPath($scriptPath)
    $launcherArguments = New-AutoThemeHiddenLauncherArguments -EnginePath $engine -ScriptPath $scriptPath -ScriptArguments $ScriptArguments
    New-ScheduledTaskAction -Execute $wscript -Argument $launcherArguments
}

function New-AutoThemeLogonTaskXml {
    param(
        [string] $UserName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name,
        [string] $EnginePath = (Get-AutoThemePowerShellPath),
        [string] $LauncherHostPath = (Get-AutoThemeWScriptPath),
        [string] $LauncherPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'RunHidden.vbs')),
        [string] $ScriptPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\AutoTheme\AutoTheme.ps1'))
    )
    $escapedUser = [System.Security.SecurityElement]::Escape($UserName)
    $escapedLauncherHost = [System.Security.SecurityElement]::Escape($LauncherHostPath)
    $launcherArguments = New-AutoThemeHiddenLauncherArguments -EnginePath $EnginePath -ScriptPath $ScriptPath -ScriptArguments @('-Mode', 'Sync') -LauncherPath $LauncherPath
    $escapedLauncherArguments = [System.Security.SecurityElement]::Escape($launcherArguments)
    @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Synchronize the current theme after the desktop finishes starting at sign-in.</Description></RegistrationInfo>
  <Triggers><LogonTrigger><Enabled>true</Enabled><UserId>$escapedUser</UserId><Delay>PT30S</Delay></LogonTrigger></Triggers>
  <Principals><Principal id="Author"><UserId>$escapedUser</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT5M</ExecutionTimeLimit><Enabled>true</Enabled></Settings>
  <Actions Context="Author"><Exec><Command>$escapedLauncherHost</Command><Arguments>$escapedLauncherArguments</Arguments></Exec></Actions>
</Task>
"@
}

function Register-AutoThemeTask {
    param(
        [Parameter(Mandatory)][string] $Name,
        [Parameter(Mandatory)] $Action,
        [Parameter(Mandatory)] $Trigger,
        [switch] $StartWhenAvailable
    )
    $principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    $settingsArgs = @{
        AllowStartIfOnBatteries = $true
        DontStopIfGoingOnBatteries = $true
        MultipleInstances = 'IgnoreNew'
        ExecutionTimeLimit = (New-TimeSpan -Minutes 5)
    }
    if ($StartWhenAvailable) { $settingsArgs.StartWhenAvailable = $true }
    $settings = New-ScheduledTaskSettingsSet @settingsArgs
    Register-ScheduledTask -TaskName $Name -Action $Action -Trigger $Trigger -Principal $principal -Settings $settings -Force | Out-Null
    "[OK] $Name"
}

function New-AutoThemeResumeTaskXml {
    param(
        [string] $UserName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name,
        [string] $EnginePath = (Get-AutoThemePowerShellPath),
        [string] $LauncherHostPath = (Get-AutoThemeWScriptPath),
        [string] $LauncherPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'RunHidden.vbs')),
        [string] $ScriptPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\AutoTheme\AutoTheme.ps1'))
    )
    $escapedUser = [System.Security.SecurityElement]::Escape($userName)
    $escapedLauncherHost = [System.Security.SecurityElement]::Escape($LauncherHostPath)
    $launcherArguments = New-AutoThemeHiddenLauncherArguments -EnginePath $EnginePath -ScriptPath $ScriptPath -ScriptArguments @('-Mode', 'Sync') -LauncherPath $LauncherPath
    $escapedLauncherArguments = [System.Security.SecurityElement]::Escape($launcherArguments)
    @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Synchronize the current theme after Windows resumes from sleep.</Description></RegistrationInfo>
  <Triggers><EventTrigger><Enabled>true</Enabled><Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name='Microsoft-Windows-Power-Troubleshooter'] and EventID=1]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription></EventTrigger></Triggers>
  <Principals><Principal id="Author"><UserId>$escapedUser</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT5M</ExecutionTimeLimit><Enabled>true</Enabled></Settings>
  <Actions Context="Author"><Exec><Command>$escapedLauncherHost</Command><Arguments>$escapedLauncherArguments</Arguments></Exec></Actions>
</Task>
"@
}

function Register-AutoThemeResumeTask {
    $xml = New-AutoThemeResumeTaskXml
    Register-ScheduledTask -TaskName 'WinBox-AutoTheme-ResumeSync' -Xml $xml -Force | Out-Null
    '[OK] WinBox-AutoTheme-ResumeSync'
}

function Register-AutoThemeLogonSyncTask {
    $xml = New-AutoThemeLogonTaskXml
    Register-ScheduledTask -TaskName 'WinBox-AutoTheme-Sync' -Xml $xml -Force | Out-Null
    '[OK] WinBox-AutoTheme-Sync'
}

function Update-AutoThemeSolarTasks {
    param([Parameter(Mandatory)][hashtable] $Config)
    $configuredNow = Get-ConfiguredLocalNow -TimeZoneId ([string]$Config.TimeZoneId)
    $events = Get-SunriseSunset -Date $configuredNow -Latitude ([double]$Config.Latitude) -Longitude ([double]$Config.Longitude) -TimeZoneId ([string]$Config.TimeZoneId)
    $sunrise = $events.Sunrise.AddMinutes([double]$Config.SunriseOffsetMinutes)
    $sunset = $events.Sunset.AddMinutes([double]$Config.SunsetOffsetMinutes)
    if ($sunrise.Date -ne $events.Date -or $sunset.Date -ne $events.Date -or $sunrise -ge $sunset) {
        throw 'Configured offsets produce invalid event times for this date.'
    }
    $timeZone = [TimeZoneInfo]::FindSystemTimeZoneById([string]$Config.TimeZoneId)
    $machineSunrise = [TimeZoneInfo]::ConvertTimeFromUtc([TimeZoneInfo]::ConvertTimeToUtc([datetime]::SpecifyKind($sunrise, [DateTimeKind]::Unspecified), $timeZone), [TimeZoneInfo]::Local)
    $machineSunset = [TimeZoneInfo]::ConvertTimeFromUtc([TimeZoneInfo]::ConvertTimeToUtc([datetime]::SpecifyKind($sunset, [DateTimeKind]::Unspecified), $timeZone), [TimeZoneInfo]::Local)
    Register-AutoThemeTask -Name 'WinBox-AutoTheme-Light' -Action (New-AutoThemeAction -ScriptArguments @('-Mode', 'Sync')) -Trigger (New-ScheduledTaskTrigger -Daily -At $machineSunrise) -StartWhenAvailable
    Register-AutoThemeTask -Name 'WinBox-AutoTheme-Dark' -Action (New-AutoThemeAction -ScriptArguments @('-Mode', 'Sync')) -Trigger (New-ScheduledTaskTrigger -Daily -At $machineSunset) -StartWhenAvailable
}

function Remove-AutoThemeTasks {
    foreach ($taskName in Get-WinBoxTaskNames) {
        if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        }
        "[OK] $taskName"
    }
}

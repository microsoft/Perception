#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "perception-schedule-test-$([guid]::NewGuid().ToString('N'))"
try {
    $null = New-Item -Path $testRoot -ItemType Directory
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\Set-CollectionSchedule.ps1') -Destination $testRoot
    $global:PerceptionScheduleTest = @{ installed = $false; registered = $null; trigger = $null }
    function Get-ScheduledTask {
        param($TaskName)
        if ($global:PerceptionScheduleTest.installed) { [pscustomobject]@{ TaskName = $global:PerceptionScheduleTest.registered; State = 'Ready' } }
    }
    function Get-ScheduledTaskInfo {
        param($TaskName)
        @{ NextRunTime = [datetime]::Today.AddDays(1); LastTaskResult = 0 }
    }
    function New-ScheduledTaskTrigger {
        param([switch]$Once, [switch]$Daily, [switch]$Weekly, $At, $RepetitionInterval, $DaysOfWeek)
        $global:PerceptionScheduleTest.trigger = @{ Once = $Once; Daily = $Daily; Weekly = $Weekly; At = $At; Interval = $RepetitionInterval; Day = $DaysOfWeek }
        return $global:PerceptionScheduleTest.trigger
    }
    function New-ScheduledTaskAction { param($Execute, $Argument, $WorkingDirectory) @{ Execute = $Execute; Argument = $Argument } }
    function New-ScheduledTaskPrincipal { param($UserId, $LogonType, $RunLevel) @{ User = $UserId; Type = $LogonType } }
    function New-ScheduledTaskSettingsSet { param([switch]$StartWhenAvailable, $MultipleInstances, $ExecutionTimeLimit) @{} }
    function Register-ScheduledTask {
        param($TaskName, $Action, $Trigger, $Principal, $Settings, [switch]$Force)
        if ($Action.Argument -notmatch '-NonInteractive' -or $Action.Argument -notmatch 'Collect-PerceptionData.ps1') { throw 'Incorrect task action.' }
        if ($Principal.Type -ne 'Interactive') { throw 'Incorrect logon type.' }
        $global:PerceptionScheduleTest.registered = $TaskName
        $global:PerceptionScheduleTest.installed = $true
    }
    function Unregister-ScheduledTask { param($TaskName, [switch]$Confirm) $global:PerceptionScheduleTest.installed = $false }
    $schedule = Join-Path $testRoot 'Set-CollectionSchedule.ps1'
    $null = & $schedule -Frequency hourly
    if (-not $global:PerceptionScheduleTest.trigger.Once -or $global:PerceptionScheduleTest.trigger.Interval.TotalHours -ne 1) { throw 'Invalid hourly trigger.' }
    $null = & $schedule -Frequency daily -Time '14:30'
    if (-not $global:PerceptionScheduleTest.trigger.Daily -or $global:PerceptionScheduleTest.trigger.At.Hour -ne 14 -or $global:PerceptionScheduleTest.trigger.At.Minute -ne 30) { throw 'Invalid daily trigger.' }
    $null = & $schedule -Frequency weekly -Time '10:15' -Day Friday
    if (-not $global:PerceptionScheduleTest.trigger.Weekly -or $global:PerceptionScheduleTest.trigger.Day -ne 'Friday') { throw 'Invalid weekly trigger.' }
    $state = & $schedule -Frequency status | ConvertFrom-Json
    if (-not $state.installed -or $state.lastResult -ne 0) { throw 'Task status was not verified.' }
    $null = & $schedule -Frequency off
    if ($global:PerceptionScheduleTest.installed) { throw 'Task was not removed.' }
    Write-Output 'PASS: hourly, daily, weekly, status, removal, action and interactive principal (mocked Task Scheduler).'
}
finally {
    Remove-Variable -Name PerceptionScheduleTest -Scope Global -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}

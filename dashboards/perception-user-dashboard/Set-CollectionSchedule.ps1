#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('hourly', 'daily', 'weekly', 'off', 'status')][string]$Frequency,
    [ValidatePattern('^([01]\d|2[0-3]):[0-5]\d$')][string]$Time = '09:00',
    [ValidateSet('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')][string]$Day = 'Monday'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
    [Text.Encoding]::UTF8.GetBytes($PSScriptRoot.ToLowerInvariant()))).Substring(0, 12)
$taskName = "PerceptionDashboard-$hash"
$existing = @(Get-ScheduledTask | Where-Object TaskName -EQ $taskName)
if ($Frequency -eq 'status') {
    if ($existing.Count) {
        $info = Get-ScheduledTaskInfo -TaskName $taskName
        @{
            installed = $true; taskName = $taskName; state = [string]$existing[0].State
            nextRun = $info.NextRunTime.ToString('o'); lastResult = $info.LastTaskResult
        } | ConvertTo-Json -Compress
    } else { @{ installed = $false; taskName = $taskName } | ConvertTo-Json -Compress }
    return
}
if ($Frequency -eq 'off') {
    if ($existing.Count) { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false }
} else {
    $at = [datetime]::Today.Add([timespan]::Parse($Time))
    $trigger = switch ($Frequency) {
        'hourly' { New-ScheduledTaskTrigger -Once -At ([datetime]::Now.AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Hours 1) }
        'daily' { New-ScheduledTaskTrigger -Daily -At $at }
        'weekly' { New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Day -At $at }
    }
    $script = Join-Path $PSScriptRoot 'Collect-PerceptionData.ps1'
    $action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument "-NoLogo -NoProfile -NonInteractive -File `"$script`"" -WorkingDirectory $PSScriptRoot
    $principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 6)
    $null = Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force
    if ((Get-ScheduledTask -TaskName $taskName).State -eq 'Disabled') { throw 'The registered task is disabled.' }
}
$config = @{ frequency = $Frequency; time = $Time; day = $Day; taskName = $taskName }
$temporary = Join-Path $PSScriptRoot 'data\schedule.tmp'
$null = New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot 'data') -Force
$config | ConvertTo-Json | Set-Content -LiteralPath $temporary -Encoding utf8
[IO.File]::Move($temporary, (Join-Path $PSScriptRoot 'data\schedule.json'), $true)
$config | ConvertTo-Json -Compress

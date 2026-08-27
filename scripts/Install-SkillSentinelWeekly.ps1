[CmdletBinding(SupportsShouldProcess=$true)]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runner = Join-Path $PSScriptRoot 'Start-WeeklySkillSentinel.ps1'
$taskName = 'SkillSentinelWeeklyUpdateAndScan'
$taskArguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $runner + '"'
$startupCommand = 'powershell.exe ' + $taskArguments

if ($WhatIfPreference) {
  Write-Output "Would register weekly task: $taskName (Sunday at 03:00)"
  Write-Output "Would register startup fallback: $taskName"
  return
}

if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw "Weekly runner is missing: $runner" }

try {
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $taskArguments
  $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 03:00
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Description 'Updates approved Skill Sentinel scanners, then scans installed Codex skills, plugins, and DSH profiles.' -Force | Out-Null
  Write-Output "Task Scheduler: $taskName"
} catch {
  $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  New-Item -Path $runKey -Force | Out-Null
  New-ItemProperty -Path $runKey -Name $taskName -Value $startupCommand -PropertyType String -Force | Out-Null
  Write-Output "Current-user startup fallback: $taskName (runs only when at least seven days have elapsed)"
}

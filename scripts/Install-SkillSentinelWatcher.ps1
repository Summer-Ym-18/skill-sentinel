[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$watcher = Join-Path $PSScriptRoot 'Watch-SkillSentinel.ps1'
$taskName = 'SkillSentinelImmediateScan'
$taskCommand = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $watcher + '"'
$registration = $null
try {
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $watcher + '"')
  $trigger = New-ScheduledTaskTrigger -AtLogOn
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Description 'Immediately scans changed Codex skills, plugins, and DSH profiles after installation.' -Force | Out-Null
  $registration = "Task Scheduler: $taskName"
} catch {
  $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  New-Item -Path $runKey -Force | Out-Null
  New-ItemProperty -Path $runKey -Name $taskName -Value $taskCommand -PropertyType String -Force | Out-Null
  $registration = "Current-user startup entry: $taskName"
}
Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',$watcher) -WindowStyle Hidden
Write-Output $registration

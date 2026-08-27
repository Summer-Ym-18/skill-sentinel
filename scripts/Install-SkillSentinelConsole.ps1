[CmdletBinding(SupportsShouldProcess=$true)]
param([switch]$Update)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$runtime = Join-Path $env:SystemDrive 'SkillSentinelRuntime'
$activeManifest = Join-Path $runtime 'active.json'
$launcher = Join-Path $project 'Launch-SkillSentinelUI.cmd'
$visualLauncher = Join-Path $project 'Launch-SkillSentinelUI.vbs'
$desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::DesktopDirectory)
if (-not $desktop) { $desktop = Join-Path $env:USERPROFILE 'Desktop' }
$shortcut = Join-Path $desktop 'Skill Sentinel.lnk'

if ($WhatIfPreference) {
  Write-Output "Would install or validate approved scanner engines: $activeManifest"
  Write-Output "Would enable immediate watcher: $(Join-Path $PSScriptRoot 'Install-SkillSentinelWatcher.ps1')"
  Write-Output "Would enable weekly update-and-scan task: $(Join-Path $PSScriptRoot 'Install-SkillSentinelWeekly.ps1')"
  Write-Output "Would create desktop shortcut with wscript.exe: $shortcut"
  return
}

if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) { throw "UI launcher is missing: $launcher" }
if (-not (Test-Path -LiteralPath $visualLauncher -PathType Leaf)) { throw "Console-free UI launcher is missing: $visualLauncher" }
if ($Update -or -not (Test-Path -LiteralPath $activeManifest -PathType Leaf)) {
  & (Join-Path $PSScriptRoot 'Install-SkillSentinel.ps1')
  if ($LASTEXITCODE -ne 0) { throw "Scanner-engine installation failed with exit code $LASTEXITCODE." }
  Write-Output 'Approved scanner engines installed and validated.'
} else {
  Write-Output 'Validated scanner engines already present; use -Update to refresh them.'
}

$watcherResult = & (Join-Path $PSScriptRoot 'Install-SkillSentinelWatcher.ps1')
Write-Output "Immediate watcher: $($watcherResult -join '; ')"
$weeklyResult = & (Join-Path $PSScriptRoot 'Install-SkillSentinelWeekly.ps1')
Write-Output "Weekly update and scan: $($weeklyResult -join '; ')"

New-Item -ItemType Directory -Path $desktop -Force | Out-Null
$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut($shortcut)
$link.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
$link.Arguments = '"' + $visualLauncher + '"'
$link.WorkingDirectory = $project
$link.IconLocation = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe,0"
$link.Description = 'Open the Skill Sentinel local security scan console.'
$link.Save()
Write-Output "Desktop shortcut created: $shortcut"

$preflight = & (Join-Path $PSScriptRoot 'Test-DockerPrerequisites.ps1')
Write-Output ("Docker/WSL check: " + ((@($preflight.recommendation)) -join ' '))

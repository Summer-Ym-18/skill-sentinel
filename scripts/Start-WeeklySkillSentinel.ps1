[CmdletBinding(SupportsShouldProcess=$true)]
param(
  [ValidateRange(1,365)][int]$MinimumIntervalDays = 7,
  [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

$mutex = [Threading.Mutex]::new($false, 'SkillSentinelWeeklyUpdateAndScan')
if (-not $mutex.WaitOne(0)) { exit 0 }

try {
  $runtime = Get-SkillSentinelRuntimeRoot
  $statePath = Join-Path $runtime 'weekly-state.json'
  $lastSuccess = $null
  if (Test-Path -LiteralPath $statePath) {
    try {
      $state = Read-SkillSentinelJson -Path $statePath
      if ($state.lastSuccessfulRunAt) { $lastSuccess = [datetime]::Parse($state.lastSuccessfulRunAt).ToUniversalTime() }
    } catch {
      Write-Warning 'Weekly state was unreadable; the update and scan will run again.'
    }
  }

  $dueAt = if ($lastSuccess) { $lastSuccess.AddDays($MinimumIntervalDays) } else { [datetime]::MinValue.ToUniversalTime() }
  $isDue = $Force -or ([datetime]::UtcNow -ge $dueAt)
  if (-not $isDue) {
    Write-Output "skip: next eligible weekly run is $($dueAt.ToString('o'))"
    return
  }
  if ($WhatIfPreference) {
    Write-Output 'would-run: update approved engines, then scan installed targets'
    return
  }

  & (Join-Path $PSScriptRoot 'Invoke-WeeklySkillSentinel.ps1')
  if ($LASTEXITCODE -ne 0) { throw 'Weekly update-and-scan runner returned a nonzero exit code.' }
  Write-SkillSentinelJson -Path $statePath -Object ([pscustomobject]@{
    schemaVersion = 1
    lastSuccessfulRunAt = [datetime]::UtcNow.ToString('o')
  })
  Write-Output 'completed: weekly update and scan finished'
} finally {
  $mutex.ReleaseMutex()
  $mutex.Dispose()
}

[CmdletBinding()]
param(
  [int]$DebounceSeconds = 12,
  [switch]$Once
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')
$watcherMutex = [Threading.Mutex]::new($false, 'SkillSentinelImmediateWatcher')
if (-not $watcherMutex.WaitOne(0)) { exit 0 }

function Get-ChangedInstallRoot {
  param([Parameter(Mandatory)][string]$ChangedPath, [object[]]$Roots)
  foreach ($root in $Roots) {
    if (-not (Test-Path -LiteralPath $root.path -PathType Container)) { continue }
    $prefix = $root.path.TrimEnd('\') + '\'
    if (-not $ChangedPath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
    $relative = $ChangedPath.Substring($prefix.Length)
    $firstPart = @($relative -split '[\\/]' | Where-Object { $_ } | Select-Object -First 1)
    if (-not $firstPart) { continue }
    $target = Join-Path $root.path $firstPart[0]
    if (Test-Path -LiteralPath $target -PathType Container) { return $target }
  }
  $null
}

$roots = @(
  [pscustomobject]@{ path = Expand-SkillSentinelPath -Path '%USERPROFILE%\.codex\skills' },
  [pscustomobject]@{ path = Expand-SkillSentinelPath -Path '%USERPROFILE%\.codex\plugins' },
  [pscustomobject]@{ path = Expand-SkillSentinelPath -Path '%USERPROFILE%\.dsh\profiles' }
)
$watchers = [System.Collections.Generic.List[object]]::new()
foreach ($root in $roots) {
  if (-not (Test-Path -LiteralPath $root.path -PathType Container)) { continue }
  $watcher = [IO.FileSystemWatcher]::new($root.path)
  $watcher.IncludeSubdirectories = $true
  $watcher.NotifyFilter = [IO.NotifyFilters]'FileName, DirectoryName, LastWrite'
  $watcher.EnableRaisingEvents = $true
  foreach ($eventName in @('Created','Changed','Renamed')) {
    Register-ObjectEvent -InputObject $watcher -EventName $eventName -SourceIdentifier ("SkillSentinel." + $eventName + "." + [guid]::NewGuid()) | Out-Null
  }
  $watchers.Add($watcher)
}
if ($watchers.Count -eq 0) { throw 'No Codex or DSH install directories are available to watch.' }

$pending = @{}
$lastEventAt = $null
try {
  while ($true) {
    $event = Wait-Event -Timeout 2
    if ($event) {
      $path = $event.SourceEventArgs.FullPath
      $target = Get-ChangedInstallRoot -ChangedPath $path -Roots $roots
      if ($target) {
        $pending[$target] = $true
        $lastEventAt = Get-Date
      }
      Remove-Event -EventIdentifier $event.EventIdentifier -ErrorAction SilentlyContinue
    }
    if ($pending.Count -gt 0 -and $lastEventAt -and ((Get-Date) -ge $lastEventAt.AddSeconds($DebounceSeconds))) {
      foreach ($target in @($pending.Keys)) {
        & (Join-Path $PSScriptRoot 'Scan-SkillSentinel.ps1') -TargetPath $target
      }
      $pending = @{}
      $lastEventAt = $null
      if ($Once) { break }
    }
  }
} finally {
  foreach ($watcher in $watchers) { $watcher.Dispose() }
  Get-EventSubscriber | Where-Object { $_.SourceIdentifier -like 'SkillSentinel.*' } | Unregister-Event -ErrorAction SilentlyContinue
  $watcherMutex.ReleaseMutex()
  $watcherMutex.Dispose()
}

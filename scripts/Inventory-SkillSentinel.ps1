[CmdletBinding()]
param(
  [string]$Root,
  [string]$OutputPath,
  [switch]$IncludeCaches
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

function Add-ChildrenAsTargets {
  param([System.Collections.Generic.List[object]]$Targets, [string]$Path, [string]$Kind, [switch]$IncludeCaches)
  if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return }
  Get-ChildItem -LiteralPath $Path -Directory -Force |
    Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
    ForEach-Object {
      $child = $_
      if (($Kind -eq 'codex-plugin') -and (-not $IncludeCaches) -and ($child.Name -in @('cache','.plugin-appserver','.remote-plugin-install-staging'))) {
        return
      }
      if ($Kind -eq 'dsh-profile') {
        $dshMarkers = @('cordis.yml','cordis.patch.yml','dsh.profile.bundles')
        $isProfile = @($dshMarkers | Where-Object { Test-Path -LiteralPath (Join-Path $child.FullName $_) -PathType Leaf }).Count -gt 0
        if (-not $isProfile) { return }
      }
      $Targets.Add([pscustomobject]@{
        id = "$Kind/$($child.Name)"
        kind = $Kind
        path = $child.FullName
        sha256 = Get-DirectoryFingerprint -Path $child.FullName
      })
    }
}

function Get-DshArtifactEntries {
  param([object[]]$Targets)
  $names = @('package.json','pnpm-lock.yaml','package-lock.json','yarn.lock','dsh.profile.bundles','cordis.patch.yml')
  $items = [System.Collections.Generic.List[object]]::new()
  foreach ($target in $Targets | Where-Object { $_.kind -eq 'dsh-profile' }) {
    Get-ChildItem -LiteralPath $target.path -File -Recurse -Force |
      Where-Object { $_.Name -in $names } |
      ForEach-Object {
        $items.Add([pscustomobject]@{
          targetId = $target.id
          name = $_.Name
          sha256 = Get-FileFingerprint -Path $_.FullName
        })
      }
  }
  @($items)
}

$targets = [System.Collections.Generic.List[object]]::new()
if ($Root) {
  $resolvedRoot = (Resolve-Path -LiteralPath $Root).Path
  Add-ChildrenAsTargets -Targets $targets -Path (Join-Path $resolvedRoot 'codex/skills') -Kind 'codex-skill' -IncludeCaches:$IncludeCaches
  Add-ChildrenAsTargets -Targets $targets -Path (Join-Path $resolvedRoot 'codex/plugins') -Kind 'codex-plugin' -IncludeCaches:$IncludeCaches
  Add-ChildrenAsTargets -Targets $targets -Path (Join-Path $resolvedRoot 'dsh/profiles') -Kind 'dsh-profile' -IncludeCaches:$IncludeCaches
} else {
  foreach ($entry in Get-DiscoveryRoots) {
    switch ($entry.kind) {
      'codex-skill-root' { Add-ChildrenAsTargets -Targets $targets -Path $entry.path -Kind 'codex-skill' -IncludeCaches:$IncludeCaches }
      'codex-plugin-root' { Add-ChildrenAsTargets -Targets $targets -Path $entry.path -Kind 'codex-plugin' -IncludeCaches:$IncludeCaches }
      'dsh-profile-root' { Add-ChildrenAsTargets -Targets $targets -Path $entry.path -Kind 'dsh-profile' -IncludeCaches:$IncludeCaches }
    }
  }
}

$inventory = [pscustomobject]@{
  schemaVersion = 1
  generatedAt = (Get-Date).ToUniversalTime().ToString('o')
  targets = @($targets | Sort-Object kind,id)
  dshArtifacts = @(Get-DshArtifactEntries -Targets @($targets))
}
if ($OutputPath) { Write-SkillSentinelJson -Object $inventory -Path $OutputPath }
$inventory

Set-StrictMode -Version Latest

function Get-SkillSentinelRoot {
  Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
}

function Get-SkillSentinelRuntimeRoot {
  if ($env:SKILL_SENTINEL_RUNTIME) { return $env:SKILL_SENTINEL_RUNTIME }
  Join-Path $env:SystemDrive 'SkillSentinelRuntime'
}

function Read-SkillSentinelJson {
  param([Parameter(Mandatory)][string]$Path)
  Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
}

function Expand-SkillSentinelPath {
  param([Parameter(Mandatory)][string]$Path)
  [Environment]::ExpandEnvironmentVariables($Path)
}

function Get-FileFingerprint {
  param([Parameter(Mandatory)][string]$Path)
  $stream = [IO.File]::OpenRead($Path)
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','').ToLowerInvariant()
  } finally {
    $sha.Dispose()
    $stream.Dispose()
  }
}

function Get-DirectoryFingerprint {
  param([Parameter(Mandatory)][string]$Path)
  $entries = Get-ChildItem -LiteralPath $Path -File -Recurse -Force |
    Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
    Sort-Object FullName |
    ForEach-Object {
      $relative = $_.FullName.Substring($Path.Length).TrimStart('\','/')
      $relative + [char]0 + (Get-FileFingerprint -Path $_.FullName)
    }
  $bytes = [Text.Encoding]::UTF8.GetBytes(($entries -join [Environment]::NewLine))
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
  } finally {
    $sha.Dispose()
  }
}

function Get-ApprovedUpstreams {
  $root = Get-SkillSentinelRoot
  (Read-SkillSentinelJson -Path (Join-Path $root 'config/upstreams.json')).engines
}

function Get-DiscoveryRoots {
  $root = Get-SkillSentinelRoot
  (Read-SkillSentinelJson -Path (Join-Path $root 'config/targets.json')).roots |
    ForEach-Object {
      [pscustomobject]@{ kind = $_.kind; path = Expand-SkillSentinelPath -Path $_.path }
    }
}

function ConvertTo-SafePath {
  param([AllowNull()][string]$Text)
  if ($null -eq $Text) { return $null }
  $userProfilePath = [Environment]::GetFolderPath('UserProfile')
  $project = Get-SkillSentinelRoot
  $Text.Replace($userProfilePath, '~').Replace($project, '.')
}

function Write-SkillSentinelJson {
  param([Parameter(Mandatory)]$Object, [Parameter(Mandatory)][string]$Path)
  $parent = Split-Path -Parent $Path
  New-Item -ItemType Directory -Path $parent -Force | Out-Null
  $Object | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $Path -Encoding utf8
}

function Promote-Candidate {
  param(
    [Parameter(Mandatory)][string]$Candidate,
    [Parameter(Mandatory)][string]$Active
  )
  if (-not (Test-Path -LiteralPath $Candidate -PathType Container)) {
    throw "Candidate directory does not exist: $Candidate"
  }
  if (-not (Test-Path -LiteralPath (Join-Path $Candidate 'VALIDATED'))) {
    throw "Candidate has not passed validation: $Candidate"
  }
  $parent = Split-Path -Parent $Active
  New-Item -ItemType Directory -Path $parent -Force | Out-Null
  $backup = "$Active.previous"
  if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
  if (Test-Path -LiteralPath $Active) { Move-Item -LiteralPath $Active -Destination $backup }
  try {
    Move-Item -LiteralPath $Candidate -Destination $Active
    if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
  } catch {
    if ((-not (Test-Path -LiteralPath $Active)) -and (Test-Path -LiteralPath $backup)) {
      Move-Item -LiteralPath $backup -Destination $Active
    }
    throw
  }
}

function Promote-VersionManifest {
  param(
    [Parameter(Mandatory)][string]$CandidateManifest,
    [Parameter(Mandatory)][string]$ActiveManifest
  )
  if (-not (Test-Path -LiteralPath $CandidateManifest -PathType Leaf)) {
    throw "Candidate manifest does not exist: $CandidateManifest"
  }
  $parent = Split-Path -Parent $ActiveManifest
  New-Item -ItemType Directory -Path $parent -Force | Out-Null
  $backup = "$ActiveManifest.previous"
  if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }
  if (Test-Path -LiteralPath $ActiveManifest) { Move-Item -LiteralPath $ActiveManifest -Destination $backup }
  try {
    Move-Item -LiteralPath $CandidateManifest -Destination $ActiveManifest
    if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }
  } catch {
    if ((-not (Test-Path -LiteralPath $ActiveManifest)) -and (Test-Path -LiteralPath $backup)) {
      Move-Item -LiteralPath $backup -Destination $ActiveManifest
    }
    throw
  }
}

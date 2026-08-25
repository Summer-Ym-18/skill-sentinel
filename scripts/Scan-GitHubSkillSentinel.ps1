[CmdletBinding()]
param(
  [Parameter(Mandatory)][string[]]$RepositoryUrl,
  [switch]$ValidateOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

function ConvertTo-CanonicalGitHubRepository {
  param([Parameter(Mandatory)][string]$Url)
  $uri = $null
  if (-not [uri]::TryCreate($Url, [uriKind]::Absolute, [ref]$uri)) {
    throw "Repository URL is not absolute: $Url"
  }
  if ($uri.Scheme -ne 'https' -or $uri.Host.ToLowerInvariant() -notin @('github.com','www.github.com') -or -not $uri.IsDefaultPort) {
    throw "Repository URL must use public HTTPS on github.com: $Url"
  }
  if ($uri.UserInfo -or $uri.Query -or $uri.Fragment) {
    throw "Repository URL cannot include credentials, a query, or a fragment: $Url"
  }
  $parts = @($uri.AbsolutePath.Trim('/') -split '/')
  if ($parts.Count -ne 2 -or $parts[0] -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]{0,38}$' -or $parts[1] -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]{0,99}$') {
    throw "Repository URL must be exactly https://github.com/<owner>/<repo>: $Url"
  }
  $owner = $parts[0]
  $repository = $parts[1] -replace '\.git$',''
  if (-not $repository) { throw "Repository name is empty: $Url" }
  [pscustomobject]@{
    sourceUrl = $Url
    owner = $owner
    repository = $repository
    cloneUrl = "https://github.com/$owner/$repository.git"
  }
}

$repositories = @($RepositoryUrl | ForEach-Object { ConvertTo-CanonicalGitHubRepository -Url $_ })
if ($ValidateOnly) {
  $repositories
  return
}

$git = Get-Command git -ErrorAction Stop
$runtime = Get-SkillSentinelRuntimeRoot
$stagingRoot = Join-Path $runtime 'github-staging'
New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
$stagingRootResolved = (Resolve-Path -LiteralPath $stagingRoot).Path.TrimEnd('\') + '\'
$oldNoSystem = $env:GIT_CONFIG_NOSYSTEM
$oldAttrNoSystem = $env:GIT_ATTR_NOSYSTEM
$env:GIT_CONFIG_NOSYSTEM = '1'
$env:GIT_ATTR_NOSYSTEM = '1'
try {
  foreach ($repository in $repositories) {
    $checkout = Join-Path $stagingRoot ([guid]::NewGuid().ToString('N'))
    try {
      & $git.Source -c 'core.hooksPath=NUL' -c 'protocol.file.allow=never' clone --depth 1 --filter=blob:none $repository.cloneUrl $checkout
      if ($LASTEXITCODE -ne 0) { throw "Git clone failed for $($repository.cloneUrl) with exit code $LASTEXITCODE." }
      $scanOutput = @(& (Join-Path $PSScriptRoot 'Scan-SkillSentinel.ps1') -TargetPath $checkout)
      $reports = @($scanOutput | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'summary.json') })
      if ($reports.Count -eq 0) { throw "Scanner did not produce a report for $($repository.cloneUrl)." }
      $reports
    } finally {
      if (Test-Path -LiteralPath $checkout -PathType Container) {
        $checkoutResolved = (Resolve-Path -LiteralPath $checkout).Path
        if (-not $checkoutResolved.StartsWith($stagingRootResolved, [StringComparison]::OrdinalIgnoreCase)) {
          throw "Refusing to remove a path outside GitHub staging: $checkoutResolved"
        }
        Remove-Item -LiteralPath $checkoutResolved -Recurse -Force
      }
    }
  }
} finally {
  $env:GIT_CONFIG_NOSYSTEM = $oldNoSystem
  $env:GIT_ATTR_NOSYSTEM = $oldAttrNoSystem
}

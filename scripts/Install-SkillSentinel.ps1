[CmdletBinding()]
param(
  [switch]$Update,
  [string]$PythonPath = $env:SKILL_SENTINEL_PYTHON
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

function Get-UsablePython {
  param([string]$Requested)
  if ($Requested -and (Test-Path -LiteralPath $Requested)) { return $Requested }
  $bundled = Join-Path $env:USERPROFILE '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe'
  if (Test-Path -LiteralPath $bundled) { return $bundled }
  $command = Get-Command python -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  throw 'Python 3.11 or newer is required. Set SKILL_SENTINEL_PYTHON to its full path.'
}

function Invoke-EngineCommand {
  param([string]$File, [string[]]$Arguments, [string]$Label)
  $output = & $File @Arguments 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "$Label failed: $output" }
  $output
}

function Get-PackageVersion {
  param([string]$Pip, [string]$Name)
  $details = Invoke-EngineCommand -File $Pip -Arguments @('show',$Name) -Label "pip show $Name"
  $line = @($details -split [Environment]::NewLine | Where-Object { $_ -match '^Version:\s*' } | Select-Object -First 1)
  if (-not $line) { throw "Could not determine installed version for $Name." }
  ($line[0] -replace '^Version:\s*','').Trim()
}

$root = Get-SkillSentinelRoot
$enginesRoot = Get-SkillSentinelRuntimeRoot
$versionsRoot = Join-Path $enginesRoot 'versions'
$candidate = Join-Path $versionsRoot ([guid]::NewGuid().ToString('N'))
$activeManifest = Join-Path $enginesRoot 'active.json'
$promoted = $false
New-Item -ItemType Directory -Path $candidate -Force | Out-Null

try {
  $python = Get-UsablePython -Requested $PythonPath
  $venv = Join-Path $candidate 'python/.venv'
  Invoke-EngineCommand -File $python -Arguments @('-m','venv',$venv) -Label 'Python virtual environment setup' | Out-Null
  $pip = Join-Path $venv 'Scripts/pip.exe'
  $skillScanner = Join-Path $venv 'Scripts/skill-scanner.exe'
  $skillAudit = Join-Path $venv 'Scripts/ai-skill-audit.exe'
  Invoke-EngineCommand -File $pip -Arguments @('install','--disable-pip-version-check','--upgrade','cisco-ai-skill-scanner','ai-skill-audit') -Label 'Python scanner installation' | Out-Null
  Invoke-EngineCommand -File $skillScanner -Arguments @('--help') -Label 'Cisco scanner validation' | Out-Null
  Invoke-EngineCommand -File $skillAudit -Arguments @('--help') -Label 'skill-audit validation' | Out-Null

  $npm = (Get-Command npm -ErrorAction Stop).Source
  $nodeRoot = Join-Path $candidate 'node'
  Invoke-EngineCommand -File $npm -Arguments @('install','--prefix',$nodeRoot,'--omit=dev','--ignore-scripts','@openclaw/clawscan@latest') -Label 'ClawScan installation' | Out-Null
  $clawscan = Join-Path $nodeRoot 'node_modules/.bin/clawscan.cmd'
  Invoke-EngineCommand -File $clawscan -Arguments @('--help') -Label 'ClawScan validation' | Out-Null

  $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/google/osv-scanner/releases/latest' -Headers @{ 'User-Agent' = 'Skill-Sentinel' }
  $asset = @($release.assets | Where-Object { $_.name -match 'windows_amd64\.exe$' } | Select-Object -First 1)
  if (-not $asset) { $asset = @($release.assets | Where-Object { $_.name -match 'windows_amd64\.zip$' } | Select-Object -First 1) }
  if (-not $asset) { throw 'OSV-Scanner latest release has no Windows amd64 asset.' }
  $osvRoot = Join-Path $candidate 'osv'
  New-Item -ItemType Directory -Path $osvRoot -Force | Out-Null
  $download = Join-Path $osvRoot $asset[0].name
  Invoke-WebRequest -Uri $asset[0].browser_download_url -OutFile $download
  if ($asset[0].digest -and $asset[0].digest.StartsWith('sha256:')) {
    $expected = $asset[0].digest.Substring(7).ToLowerInvariant()
    if ((Get-FileFingerprint -Path $download) -ne $expected) { throw 'OSV-Scanner release digest mismatch.' }
  }
  if ($download.EndsWith('.zip')) {
    Expand-Archive -LiteralPath $download -DestinationPath $osvRoot -Force
    $osv = (Get-ChildItem -LiteralPath $osvRoot -Filter 'osv-scanner.exe' -Recurse -File | Select-Object -First 1).FullName
  } else {
    $osv = $download
  }
  if (-not $osv) { throw 'OSV-Scanner executable was not found after download.' }
  Invoke-EngineCommand -File $osv -Arguments @('--help') -Label 'OSV-Scanner validation' | Out-Null

  $versions = [pscustomobject]@{
    schemaVersion = 1
    installedAt = (Get-Date).ToUniversalTime().ToString('o')
    sources = @(
      [pscustomobject]@{ id='clawscan'; repository='https://github.com/openclaw/clawscan'; version=(Invoke-EngineCommand -File $clawscan -Arguments @('--version') -Label 'ClawScan version').Trim(); command=$clawscan; requiresDocker=$true },
      [pscustomobject]@{ id='cisco-ai-skill-scanner'; repository='https://github.com/cisco-ai-defense/skill-scanner'; version=(Get-PackageVersion -Pip $pip -Name 'cisco-ai-skill-scanner'); command=$skillScanner; requiresDocker=$false },
      [pscustomobject]@{ id='skill-audit'; repository='https://github.com/dawalama/skill-audit'; version=(Get-PackageVersion -Pip $pip -Name 'ai-skill-audit'); command=$skillAudit; requiresDocker=$false },
      [pscustomobject]@{ id='osv-scanner'; repository='https://github.com/google/osv-scanner'; version=$release.tag_name; command=$osv; requiresDocker=$false }
    )
  }
  $candidateManifest = Join-Path $candidate 'versions.json'
  Write-SkillSentinelJson -Object $versions -Path $candidateManifest
  New-Item -ItemType File -Path (Join-Path $candidate 'VALIDATED') -Force | Out-Null
  Promote-VersionManifest -CandidateManifest $candidateManifest -ActiveManifest $activeManifest
  $promoted = $true
  Write-Output "Installed validated engines; active manifest: $activeManifest"
} catch {
  $_.Exception.ToString() | Set-Content -LiteralPath (Join-Path $candidate 'INSTALL-ERROR.txt') -Encoding utf8
  Write-Error $_
  throw
} finally {
  if (-not $promoted -and (Test-Path -LiteralPath $candidate)) { Write-Warning "Candidate retained for diagnosis: $candidate" }
}

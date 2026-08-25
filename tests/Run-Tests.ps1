[CmdletBinding()]
param(
  [ValidateSet('Config','Inventory','Promotion','Report','ExplicitEngine','GitHub','UI','DockerPrereq','Installer','Weekly','All')]
  [string]$Case = 'All'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw $Message }
}

function Test-Config {
  $upstreams = Get-Content -LiteralPath (Join-Path $ProjectRoot 'config/upstreams.json') -Raw | ConvertFrom-Json
  Assert-True (@($upstreams.engines).Count -eq 4) 'Expected exactly four approved engines.'
  Assert-True (@($upstreams.engines.id) -contains 'cisco-ai-skill-scanner') 'Cisco engine missing.'
  Assert-True (@($upstreams.engines.id) -contains 'clawscan') 'ClawScan engine missing.'
}

function Test-Inventory {
  $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ("skill-sentinel-fixture-" + [guid]::NewGuid().ToString('N'))
  $out = Join-Path $fixtureRoot 'inventory.json'
  try {
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'codex/skills/clean-skill') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'codex/plugins/example-plugin') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'dsh/profiles/default') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'codex/skills/clean-skill/SKILL.md') -Value '# clean'
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'codex/plugins/example-plugin/package.json') -Value '{"name":"example-plugin"}'
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'dsh/profiles/default/package.json') -Value '{"name":"dsh-profile"}'
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'dsh/profiles/default/pnpm-lock.yaml') -Value 'lockfileVersion: 9'
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'dsh/profiles/default/cordis.patch.yml') -Value 'patch: safe'
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'dsh/profiles/default/.env') -Value 'TOKEN=fixture-secret-value'

    $inventory = & (Join-Path $ProjectRoot 'scripts/Inventory-SkillSentinel.ps1') -Root $fixtureRoot -OutputPath $out
    Assert-True (@($inventory.targets.kind) -contains 'dsh-profile') 'DSH profile was not discovered.'
    Assert-True (@($inventory.targets.kind) -contains 'codex-skill') 'Codex skill was not discovered.'
    Assert-True (@($inventory.dshArtifacts.name) -contains 'cordis.patch.yml') 'DSH patch was not fingerprinted.'
    $json = Get-Content -LiteralPath $out -Raw
    Assert-True (-not $json.Contains('fixture-secret-value')) 'Inventory leaked file content.'
  } finally {
    if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
  }
}

function Test-Promotion {
  . (Join-Path $ProjectRoot 'scripts/lib/Common.ps1')
  $temp = Join-Path ([IO.Path]::GetTempPath()) ("skill-sentinel-promotion-" + [guid]::NewGuid().ToString('N'))
  $active = Join-Path $temp 'active'
  $bad = Join-Path $temp 'bad-candidate'
  $good = Join-Path $temp 'good-candidate'
  try {
    New-Item -ItemType Directory -Path $active,$bad,$good -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $active 'marker.txt') -Value 'known-good'
    Set-Content -LiteralPath (Join-Path $good 'marker.txt') -Value 'new-good'
    try { Promote-Candidate -Candidate $bad -Active $active; throw 'Promotion should fail.' } catch { }
    Assert-True ((Get-Content -LiteralPath (Join-Path $active 'marker.txt') -Raw).Trim() -eq 'known-good') 'Active engine changed after failed validation.'
    New-Item -ItemType File -Path (Join-Path $good 'VALIDATED') -Force | Out-Null
    Promote-Candidate -Candidate $good -Active $active
    Assert-True ((Get-Content -LiteralPath (Join-Path $active 'marker.txt') -Raw).Trim() -eq 'new-good') 'Validated candidate was not promoted.'
  } finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
  }
}

function Test-Report {
  $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ("skill-sentinel-report-" + [guid]::NewGuid().ToString('N'))
  $reportDirectory = $null
  try {
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'codex/skills/example') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $fixtureRoot 'codex/skills/example/SKILL.md') -Value 'fixture-secret-value'
    $reportDirectory = & (Join-Path $ProjectRoot 'scripts/Scan-SkillSentinel.ps1') -Root $fixtureRoot -Full -NoEngines
    $reportMarkdown = Join-Path $reportDirectory 'summary.md'
    $reportText = Get-Content -LiteralPath $reportMarkdown -Raw
    Assert-True (-not ($reportText -match 'fixture-secret-value|C:\\Users\\')) 'Report leaked secret content or absolute user path.'
    Assert-True ($reportText -match 'Changed targets') 'Report omitted target delta.'
    Assert-True (Test-Path -LiteralPath (Join-Path $reportDirectory 'summary.sarif')) 'SARIF report was not written.'
    $explicitReport = & (Join-Path $ProjectRoot 'scripts/Scan-SkillSentinel.ps1') -TargetPath (Join-Path $fixtureRoot 'codex/skills/example') -NoEngines
    Assert-True (Test-Path -LiteralPath (Join-Path $explicitReport 'summary.json')) 'Explicit-target report was not written.'
    Remove-Item -LiteralPath $explicitReport -Recurse -Force
  } finally {
    if ($reportDirectory -and (Test-Path -LiteralPath $reportDirectory)) { Remove-Item -LiteralPath $reportDirectory -Recurse -Force }
    if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
  }
}

function Test-ExplicitEngine {
  $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ("skill-sentinel-explicit-engine-" + [guid]::NewGuid().ToString('N'))
  $oldRuntime = $env:SKILL_SENTINEL_RUNTIME
  $reportDirectory = $null
  try {
    $runtime = Join-Path $fixtureRoot 'runtime'
    $target = Join-Path $fixtureRoot ('target-' + [guid]::NewGuid().ToString('N'))
    $secondTarget = Join-Path $fixtureRoot ('target-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $runtime,$target,$secondTarget -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $target 'SKILL.md') -Value '# explicit target'
    Set-Content -LiteralPath (Join-Path $secondTarget 'SKILL.md') -Value '# second explicit target'
    $manifest = [pscustomobject]@{
      sources = @(
        [pscustomobject]@{ id='cisco-ai-skill-scanner'; command='cmd.exe' },
        [pscustomobject]@{ id='skill-audit'; command='cmd.exe' },
        [pscustomobject]@{ id='osv-scanner'; command='cmd.exe' },
        [pscustomobject]@{ id='clawscan'; command='cmd.exe' }
      )
    }
    $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runtime 'active.json') -Encoding utf8
    $env:SKILL_SENTINEL_RUNTIME = $runtime
    $reportDirectory = & (Join-Path $ProjectRoot 'scripts/Scan-SkillSentinel.ps1') -TargetPath @($target,$secondTarget)
    $summary = Get-Content -LiteralPath (Join-Path $reportDirectory 'summary.json') -Raw | ConvertFrom-Json
    Assert-True (@($summary.engineResults).Count -ge 6) "Explicit targets did not each invoke the local engines (count: $(@($summary.engineResults).Count))."
    $baseline = Get-Content -LiteralPath (Join-Path $ProjectRoot 'baseline/target-fingerprints.json') -Raw | ConvertFrom-Json
    $baselineIds = @($baseline.targets | ForEach-Object { $_.id })
    Assert-True (-not ($baselineIds -contains ('explicit/' + (Split-Path -Leaf $target)))) 'Explicit target was incorrectly written to the installed-target baseline.'
    Assert-True (-not ($baselineIds -contains ('explicit/' + (Split-Path -Leaf $secondTarget)))) 'Second explicit target was incorrectly written to the installed-target baseline.'
  } finally {
    $env:SKILL_SENTINEL_RUNTIME = $oldRuntime
    if ($reportDirectory -and (Test-Path -LiteralPath $reportDirectory)) { Remove-Item -LiteralPath $reportDirectory -Recurse -Force }
    if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
  }
}

function Test-GitHub {
  $script = Join-Path $ProjectRoot 'scripts/Scan-GitHubSkillSentinel.ps1'
  $valid = & $script -RepositoryUrl 'https://github.com/openclaw/clawscan' -ValidateOnly
  Assert-True ($valid.cloneUrl -eq 'https://github.com/openclaw/clawscan.git') 'Canonical GitHub clone URL was not produced.'
  $rejected = $false
  try {
    & $script -RepositoryUrl 'https://example.invalid/owner/repo' -ValidateOnly | Out-Null
  } catch { $rejected = $true }
  Assert-True $rejected 'Non-GitHub repository URL was accepted.'
  $rejected = $false
  try {
    & $script -RepositoryUrl 'https://github.com/owner/repo/tree/main' -ValidateOnly | Out-Null
  } catch { $rejected = $true }
  Assert-True $rejected 'Nested GitHub repository URL was accepted.'
}

function Test-UI {
  $script = Join-Path $ProjectRoot 'scripts/Start-SkillSentinelUI.ps1'
  $result = & $script -SmokeTest
  Assert-True (($result -join "`n") -match 'UI smoke test passed') 'UI smoke test did not validate the local console.'
  Assert-True (($result -join "`n") -match 'Chinese / English') 'UI smoke test did not validate bilingual resources.'
  Assert-True (Test-Path -LiteralPath (Join-Path $ProjectRoot 'Launch-SkillSentinelUI.cmd') -PathType Leaf) 'Double-click UI launcher is missing.'
}

function Test-DockerPrereq {
  $script = Join-Path $ProjectRoot 'scripts/Test-DockerPrerequisites.ps1'
  $result = & $script
  Assert-True ($null -ne $result.windowsBuild) 'Docker prerequisite check omitted the Windows build.'
  Assert-True ($null -ne $result.freeGigabytes) 'Docker prerequisite check omitted free disk space.'
  Assert-True ($null -ne $result.modernWslAvailable) 'Docker prerequisite check omitted modern WSL availability.'
  Assert-True ($null -ne $result.recommendation) 'Docker prerequisite check omitted a recommendation.'
  if (@($result.optionalFeatures.PSObject.Properties.Value) -contains 'Unknown') {
    Assert-True ((@($result.recommendation) -join "`n") -match 'Check feature state') 'Unknown Windows feature state was reported as a definite requirement.'
  }
}

function Test-Installer {
  $script = Join-Path $ProjectRoot 'scripts/Install-SkillSentinelConsole.ps1'
  $result = & $script -WhatIf
  Assert-True (($result -join "`n") -match 'Skill Sentinel.lnk') 'Installer preview omitted the desktop shortcut.'
  Assert-True (($result -join "`n") -match 'watcher') 'Installer preview omitted the immediate watcher.'
  Assert-True (($result -join "`n") -match 'wscript.exe') 'Installer preview did not use the console-free launcher.'
}

function Test-Weekly {
  $events = & (Join-Path $ProjectRoot 'scripts/Invoke-WeeklySkillSentinel.ps1') -WhatIf
  Assert-True (($events -join ',') -eq 'update,scan') 'Weekly runner must update before scan.'
}

if ($Case -eq 'Config' -or $Case -eq 'All') { Test-Config }
if ($Case -eq 'Inventory' -or $Case -eq 'All') { Test-Inventory }
if ($Case -eq 'Promotion' -or $Case -eq 'All') { Test-Promotion }
if ($Case -eq 'Report' -or $Case -eq 'All') { Test-Report }
if ($Case -eq 'ExplicitEngine' -or $Case -eq 'All') { Test-ExplicitEngine }
if ($Case -eq 'GitHub' -or $Case -eq 'All') { Test-GitHub }
if ($Case -eq 'UI' -or $Case -eq 'All') { Test-UI }
if ($Case -eq 'DockerPrereq' -or $Case -eq 'All') { Test-DockerPrereq }
if ($Case -eq 'Installer' -or $Case -eq 'All') { Test-Installer }
if ($Case -eq 'Weekly' -or $Case -eq 'All') { Test-Weekly }
Write-Output "PASS: $Case"

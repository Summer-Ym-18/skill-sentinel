# Skill Sentinel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (\`- [ ]\`) syntax for tracking.

**Goal:** Build a local, offline-first security scanner for installed Codex skills/plugins and DeepSeek Harness (DSH) plugins, powered only by mature upstream scanners.

**Architecture:** PowerShell provides discovery, immutable inventory, process orchestration, report packaging, and weekly update gating. All security judgments remain with pinned upstream projects: ClawScan/Cisco AI Skill Scanner, skill-audit, and OSV-Scanner; the wrapper adds no detection signatures or policy rules.

**Tech Stack:** PowerShell, Git, Docker Desktop, Node.js/npm, Python, upstream GitHub releases, Codex heartbeat.

**Spec:** \`C:\Users\ZHANG\Documents\Codex\2026-08-25\new-chat\outputs\skill-sentinel\docs\2026-08-25-skill-sentinel-design.md\`

## Global Constraints

- Scan source files statically; never execute code, install dependencies in a target, or log into a marketplace.
- Keep scanner sources and version locks under this folder; only the four approved upstream projects may supply engines.
- Do not add custom malware, secret, or prompt-injection detection patterns; forward targets to upstream scanners only.
- Disable cloud/LLM/remote-content paths. Reports contain masked paths/evidence and never copy \`.env\`, session, cookie, or credential contents.
- Treat \`Critical\` and \`High\` as manual-review findings; never delete, enable, or modify a target automatically.
- Discover Codex at \`%USERPROFILE%\.codex\skills\` and \`%USERPROFILE%\.codex\plugins\`; discover DSH at \`%USERPROFILE%\.dsh\profiles\*\`.
- Weekly updates run Monday 09:00 Asia/Shanghai, stage candidates separately, validate them, and atomically retain the current engine on failure.

---

## File Structure

- \`config/upstreams.json\`: four fixed repositories, licenses, refs and executable metadata.
- \`config/targets.json\`: discovery roots and optional user roots.
- \`scripts/lib/Common.ps1\`: JSON, hash, redaction, process and atomic-promotion helpers.
- \`scripts/Inventory-SkillSentinel.ps1\`: Codex/DSH inventory plus DSH lock/patch fingerprinting.
- \`scripts/Install-SkillSentinel.ps1\`: bootstrap pinned engines, without executing targets.
- \`scripts/Update-SkillSentinel.ps1\`: stage, validate, and promote upstream candidates.
- \`scripts/Scan-SkillSentinel.ps1\`: invoke upstream engines and write sanitized reports.
- \`scripts/Invoke-WeeklySkillSentinel.ps1\`: update-then-scan entrypoint.
- \`tests/Run-Tests.ps1\`: portable tests and fixtures.
- \`baseline/\`, \`runtime/\`, \`reports/\`: local state, private raw scanner artifacts, and masked reports.

### Task 1: Scaffold and source-lock configuration

**Files:**
- Create: \`config/upstreams.json\`
- Create: \`config/targets.json\`
- Create: \`.gitignore\`
- Create: \`README.md\`
- Create: \`tests/Run-Tests.ps1\`

**Interfaces:**
- Produces \`Get-ApprovedUpstreams() -> PSCustomObject[]\`; item fields are \`id\`, \`repository\`, \`license\`, \`ref\`, \`installer\`, and \`command\`.
- Produces \`Get-DiscoveryRoots() -> PSCustomObject[]\`; item fields are \`kind\` and \`path\`.

- [ ] **Step 1: Write a failing configuration test**

\`\`\`powershell
$upstreams = Get-Content "$PSScriptRoot/../config/upstreams.json" -Raw | ConvertFrom-Json
if (@($upstreams.engines).Count -ne 4) { throw 'Expected exactly four approved engines.' }
if (@($upstreams.engines.id) -notcontains 'cisco-ai-skill-scanner') { throw 'Cisco engine missing.' }
\`\`\`

- [ ] **Step 2: Run it to verify failure**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Config\`  
Expected: FAIL because configuration does not exist.

- [ ] **Step 3: Add minimum source-lock configuration**

\`\`\`json
{"engines":[
  {"id":"clawscan","repository":"https://github.com/openclaw/clawscan","license":"MIT"},
  {"id":"cisco-ai-skill-scanner","repository":"https://github.com/cisco-ai-defense/skill-scanner","license":"Apache-2.0"},
  {"id":"skill-audit","repository":"https://github.com/dawalama/skill-audit","license":"MIT"},
  {"id":"osv-scanner","repository":"https://github.com/google/osv-scanner","license":"Apache-2.0"}
]}
\`\`\`

- [ ] **Step 4: Run configuration tests**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Config\`  
Expected: PASS.

- [ ] **Step 5: Commit**

\`\`\`powershell
git add config .gitignore README.md tests/Run-Tests.ps1
git commit -m "feat: add Skill Sentinel source locks"
\`\`\`

### Task 2: Deterministic discovery and redacted inventory

**Files:**
- Create: \`scripts/lib/Common.ps1\`
- Create: \`scripts/Inventory-SkillSentinel.ps1\`
- Modify: \`tests/Run-Tests.ps1\`

**Interfaces:**
- Consumes \`config/targets.json\`.
- Produces \`New-SkillSentinelInventory [-Root <string>] [-OutputPath <string>] -> PSCustomObject\` with \`targets\`, \`files\`, \`sha256\`, \`dshArtifacts\`, and \`generatedAt\`.
- \`Get-TargetEntries() -> PSCustomObject[]\` returns existing directories; \`Get-FileFingerprint([string]$Path) -> string\` returns SHA-256 hex.

- [ ] **Step 1: Write a failing discovery test**

\`\`\`powershell
$inventory = & "$PSScriptRoot/../scripts/Inventory-SkillSentinel.ps1" -Root $fixtureRoot -OutputPath $out
if ($inventory.targets.kind -notcontains 'dsh-profile') { throw 'DSH profile was not discovered.' }
if ($inventory.dshArtifacts.name -notcontains 'cordis.patch.yml') { throw 'DSH patch was not fingerprinted.' }
\`\`\`

- [ ] **Step 2: Run it to verify failure**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Inventory\`  
Expected: FAIL because inventory script is absent.

- [ ] **Step 3: Implement target discovery and hashing**

\`\`\`powershell
function Get-FileFingerprint([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-DshArtifacts([string]$Profile) {
  Get-ChildItem -LiteralPath $Profile -File -Recurse |
    Where-Object { $_.Name -in @('package.json','pnpm-lock.yaml','package-lock.json','yarn.lock','dsh.profile.bundles','cordis.patch.yml') }
}
\`\`\`

- [ ] **Step 4: Run inventory tests**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Inventory\`  
Expected: PASS; \`.env\` content does not occur in output.

- [ ] **Step 5: Commit**

\`\`\`powershell
git add scripts/lib/Common.ps1 scripts/Inventory-SkillSentinel.ps1 tests/Run-Tests.ps1
git commit -m "feat: inventory Codex and DSH targets"
\`\`\`

### Task 3: Install and update only pinned upstream engines

**Files:**
- Create: \`scripts/Install-SkillSentinel.ps1\`
- Create: \`scripts/Update-SkillSentinel.ps1\`
- Modify: \`scripts/lib/Common.ps1\`
- Modify: \`tests/Run-Tests.ps1\`

**Interfaces:**
- Consumes \`config/upstreams.json\`.
- Produces \`engines/active/versions.json\` and versioned directories.
- \`Install-SkillSentinelEngine([pscustomobject]$Engine) -> PSCustomObject\` returns \`id\`, \`version\`, \`commit\`, \`command\`, \`status\`.
- \`Promote-Candidate([string]$Candidate,[string]$Active) -> void\` uses a same-volume rename only after validation.

- [ ] **Step 1: Write a failing failed-promotion test**

\`\`\`powershell
try { Promote-Candidate -Candidate $badCandidate -Active $active; throw 'Promotion should fail.' } catch { }
if ((Get-Content "$active/marker.txt" -Raw).Trim() -ne 'known-good') { throw 'Active engine changed after failed validation.' }
\`\`\`

- [ ] **Step 2: Run it to verify failure**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Promotion\`  
Expected: FAIL because promotion is absent.

- [ ] **Step 3: Implement source acquisition and validation**

\`\`\`powershell
git clone --depth 1 $engine.repository $candidatePath
git -C $candidatePath rev-parse HEAD | Set-Content "$candidatePath/COMMIT"
& $validator @('--help')
if ($LASTEXITCODE -ne 0) { throw "Validation failed for $($engine.id)" }
Promote-Candidate -Candidate $candidatePath -Active $activePath
\`\`\`

The script rejects repositories absent from \`upstreams.json\`, never runs a target package manager, and preserves \`engines/active\` after fetch, checksum, install, or validation error.

- [ ] **Step 4: Run promotion tests**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Promotion\`  
Expected: PASS.

- [ ] **Step 5: Perform first engine install**

Run: \`powershell -ExecutionPolicy Bypass -File scripts/Install-SkillSentinel.ps1\`  
Expected: active version manifest includes four approved engines; Docker-only ClawScan is explicitly pending until Docker Desktop runs.

- [ ] **Step 6: Commit**

\`\`\`powershell
git add scripts/Install-SkillSentinel.ps1 scripts/Update-SkillSentinel.ps1 scripts/lib/Common.ps1 tests/Run-Tests.ps1 config/upstreams.json
git commit -m "feat: stage and promote trusted scanner engines"
\`\`\`

### Task 4: Engine orchestration and safe report packaging

**Files:**
- Create: \`scripts/Scan-SkillSentinel.ps1\`
- Modify: \`scripts/lib/Common.ps1\`
- Modify: \`tests/Run-Tests.ps1\`
- Create: \`baseline/.gitkeep\`
- Create: \`reports/.gitkeep\`
- Create: \`runtime/.gitkeep\`

**Interfaces:**
- Consumes \`New-SkillSentinelInventory\`, \`engines/active/versions.json\`, and baseline hashes.
- Produces \`reports/<timestamp>/summary.json\`, \`summary.sarif\`, \`summary.md\`, and \`summary.html\`.
- \`Invoke-UpstreamScan([string]$Engine,[string]$Target,[string]$RawDirectory) -> PSCustomObject\` stores raw stdout/stderr only under \`runtime/\`.
- \`New-SanitizedReport([pscustomobject]$Inventory,[object[]]$Results) -> PSCustomObject\` masks absolute home paths and excludes source content.

- [ ] **Step 1: Write a failing report-masking test**

\`\`\`powershell
$reportText = Get-Content $reportMarkdown -Raw
if ($reportText -match 'fixture-secret-value|C:\\Users\\') { throw 'Report leaked secret content or absolute user path.' }
if ($reportText -notmatch 'Changed targets') { throw 'Report omitted target delta.' }
\`\`\`

- [ ] **Step 2: Run it to verify failure**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Report\`  
Expected: FAIL because scanner/report command is absent.

- [ ] **Step 3: Implement engine invocation and report generation**

\`\`\`powershell
$raw = Invoke-UpstreamScan -Engine $engine.id -Target $target.path -RawDirectory $runRuntime
$safe = New-SanitizedReport -Inventory $inventory -Results @($raw)
$safe | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $summaryJson -Encoding utf8
\`\`\`

The command passes local paths only, disables optional cloud/LLM analyzers where supported, preserves engine exit codes, and labels unavailable engines rather than silently succeeding.

- [ ] **Step 4: Run report and no-change tests**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Report\`  
Expected: PASS; second run reports no changed target and reuses baseline.

- [ ] **Step 5: Execute an initial local scan**

Run: \`powershell -ExecutionPolicy Bypass -File scripts/Scan-SkillSentinel.ps1 -Full\`  
Expected: timestamped reports and explicit active/unavailable engine states.

- [ ] **Step 6: Commit**

\`\`\`powershell
git add scripts/Scan-SkillSentinel.ps1 scripts/lib/Common.ps1 tests baseline reports runtime .gitignore
git commit -m "feat: scan local skills with sanitized reports"
\`\`\`

### Task 5: Weekly automation, docs, and verification

**Files:**
- Create: \`scripts/Invoke-WeeklySkillSentinel.ps1\`
- Modify: \`README.md\`
- Modify: \`tests/Run-Tests.ps1\`

**Interfaces:**
- Weekly script calls \`Update-SkillSentinel.ps1\` then \`Scan-SkillSentinel.ps1\`; returns nonzero when manual attention is needed.
- Codex heartbeat is named \`Skill Sentinel: weekly update and scan\` with Monday 09:00 Asia/Shanghai recurrence.

- [ ] **Step 1: Write a failing weekly-order test**

\`\`\`powershell
$events = & "$PSScriptRoot/../scripts/Invoke-WeeklySkillSentinel.ps1" -WhatIf
if (($events -join ',') -ne 'update,scan') { throw 'Weekly runner must update before scan.' }
\`\`\`

- [ ] **Step 2: Run it to verify failure**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case Weekly\`  
Expected: FAIL because weekly runner does not exist.

- [ ] **Step 3: Implement weekly runner and instructions**

\`\`\`powershell
if ($WhatIf) { @('update','scan'); exit 0 }
& "$PSScriptRoot/Update-SkillSentinel.ps1"
& "$PSScriptRoot/Scan-SkillSentinel.ps1"
\`\`\`

Document Docker requirements, licenses, bootstrap, report review, hash-tied exception expiry, source addition, offline behavior, and removal.

- [ ] **Step 4: Run full portable tests**

Run: \`powershell -ExecutionPolicy Bypass -File tests/Run-Tests.ps1 -Case All\`  
Expected: PASS.

- [ ] **Step 5: Create Codex weekly heartbeat**

Create heartbeat \`Skill Sentinel: weekly update and scan\` with \`FREQ=WEEKLY;BYDAY=MO;BYHOUR=9;BYMINUTE=0\`, Asia/Shanghai. It runs the weekly script, summarizes updates and High/Critical findings, and never installs unreviewed sources.

- [ ] **Step 6: Commit and record verification**

\`\`\`powershell
git add scripts/Invoke-WeeklySkillSentinel.ps1 README.md tests/Run-Tests.ps1
git commit -m "feat: schedule weekly trusted-engine scans"
git status --short
\`\`\`

## Self-Review

- **Spec coverage:** Tasks 1–2 cover pinned sources and Codex/DSH discovery; Task 3 covers isolated staged upgrades; Task 4 covers static scanning, baseline diffing, raw-artifact containment, masking, and reports; Task 5 covers scheduling and handoff.
- **Security refinement:** unredacted scanner output lives only under \`runtime/\`, is ignored by Git, and user-facing reports have no source contents, credentials, sessions, cookies, or absolute home paths.
- **No-placeholder scan:** all code steps, test commands, file paths, function names, and expected behavior are specified.
- **Consistency:** \`New-SkillSentinelInventory\`, \`Invoke-UpstreamScan\`, \`New-SanitizedReport\`, and \`Promote-Candidate\` retain the same spelling and contract throughout.


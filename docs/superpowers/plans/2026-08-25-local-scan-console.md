# Local Scan Console Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a Windows-native console for selecting local paths/drives or GitHub repositories and scanning them with the approved Skill Sentinel engines.

**Architecture:** WinForms owns only user interaction and asynchronous job status. `Scan-SkillSentinel.ps1` owns local scan orchestration. `Scan-GitHubSkillSentinel.ps1` validates and stages public GitHub repositories before delegating to the same scanner.

**Tech Stack:** Windows PowerShell 5.1, WinForms, Git, existing Cisco AI Skill Scanner, skill-audit, OSV-Scanner, optional Docker-based ClawScan.

**Spec:** `docs/superpowers/specs/2026-08-25-local-scan-console-design.md`

## Global Constraints

- Never execute target source code or install a scanned GitHub project.
- Accept only public canonical GitHub HTTPS owner/repository links.
- Keep raw engine output in the private runtime and user-visible reports sanitized.
- Do not alter the installed-target baseline from an explicit scan.
- Do not replace unavailable Docker isolation with an unisolated ClawScan run.

---

### Task 1: Repair explicit-target orchestration

**Files:**
- Modify: `tests/Run-Tests.ps1`
- Modify: `scripts/Scan-SkillSentinel.ps1`

**Interfaces:**
- Consumes: `Scan-SkillSentinel.ps1 -TargetPath <string[]>`
- Produces: engine result records for every explicit target without baseline mutation.

- [ ] **Step 1: Write the failing test**

Add an assertion that an explicit target produces an engine invocation when the active engine manifest points to a harmless fake executable.

- [ ] **Step 2: Run test to verify it fails**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case ExplicitEngine`

Expected: FAIL because the current target-path condition skips the engine block.

- [ ] **Step 3: Write minimal implementation**

Remove only the condition that suppresses the engine block for `TargetPath`; retain the existing condition that suppresses baseline writes.

- [ ] **Step 4: Run test to verify it passes**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case ExplicitEngine`

Expected: PASS.

- [ ] **Step 5: Commit**

Commit the regression test and repair.

### Task 2: Add isolated GitHub staging scan

**Files:**
- Modify: `tests/Run-Tests.ps1`
- Create: `scripts/Scan-GitHubSkillSentinel.ps1`

**Interfaces:**
- Consumes: `Scan-GitHubSkillSentinel.ps1 -RepositoryUrl <string[]>`
- Produces: sanitized report directory paths after temporary staging cleanup.

- [ ] **Step 1: Write failing validation test**

Test valid canonical GitHub URLs and rejection of a non-GitHub URL before calling Git.

- [ ] **Step 2: Run validation test to verify it fails**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case GitHub`

Expected: FAIL because no GitHub scan entry point exists.

- [ ] **Step 3: Write minimal implementation**

Validate the URI, clone using disabled hooks/file protocol, delegate to the core scanner, and remove only the generated staging directory in `finally`.

- [ ] **Step 4: Run validation test to verify it passes**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case GitHub`

Expected: PASS.

- [ ] **Step 5: Commit**

Commit the isolated GitHub scan workflow.

### Task 3: Add the WinForms console

**Files:**
- Modify: `tests/Run-Tests.ps1`
- Create: `scripts/Start-SkillSentinelUI.ps1`
- Modify: `README.md`

**Interfaces:**
- Consumes: `Start-SkillSentinelUI.ps1` and `-SmokeTest`.
- Produces: responsive local UI that launches local path, drive, and GitHub scan jobs.

- [ ] **Step 1: Write failing UI smoke test**

Assert that `Start-SkillSentinelUI.ps1 -SmokeTest` exits cleanly without opening a window.

- [ ] **Step 2: Run UI test to verify it fails**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case UI`

Expected: FAIL because the UI script is absent.

- [ ] **Step 3: Write minimal implementation**

Build the WinForms controls, drag/drop target list, drive selector, background PowerShell job, and report opener.

- [ ] **Step 4: Run UI test to verify it passes**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case UI`

Expected: PASS.

- [ ] **Step 5: Commit**

Commit the console and user documentation.

### Task 4: Verify delivery

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Run complete tests**

Run: `powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case All`

Expected: PASS: All.

- [ ] **Step 2: Exercise the GUI smoke path and GitHub input validation**

Run the display-free UI smoke test and one invalid GitHub validation invocation; inspect that neither creates a staging checkout.

- [ ] **Step 3: Commit and report verified limitations**

Commit documentation and report the Docker/WSL isolation limitation separately from working local scanners.

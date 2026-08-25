# Skill Sentinel

Skill Sentinel is a local, static, offline-first orchestration layer for mature open-source scanners. It checks installed Codex skills/plugins and DeepSeek Harness (DSH) profiles without executing target code, logging into services, or deleting anything.

## Approved engines

| Engine | Upstream | License | Role |
| --- | --- | --- | --- |
| ClawScan | openclaw/clawscan | MIT | Docker-isolated multi-scanner harness |
| Cisco AI Skill Scanner | cisco-ai-defense/skill-scanner | Apache-2.0 | Primary skill/plugin static analysis |
| skill-audit | dawalama/skill-audit | MIT | Local instruction, secret, and MCP-config audit |
| OSV-Scanner | google/osv-scanner | Apache-2.0 | Dependency vulnerability analysis |

Only the repositories in config/upstreams.json are allowed. This wrapper intentionally contains no home-grown security signatures, no cloud/LLM analysis, and no automatic remediation.

## Operating model

1. Inventory-SkillSentinel.ps1 discovers Codex and DSH targets and records hashes.
2. Scan-SkillSentinel.ps1 sends changed targets to the approved scanners.
3. Raw engine output is held under runtime; sanitized JSON, SARIF, Markdown, and HTML summaries go to reports.
4. Update-SkillSentinel.ps1 stages fixed upstream updates, validates them, and only then promotes them.

High or Critical findings require manual review. The scanner never enables, removes, or changes a skill/plugin. Exceptions belong in the baseline only with the target hash, so they expire whenever its source changes.

## Commands

    powershell -ExecutionPolicy Bypass -File .\scripts\Install-SkillSentinel.ps1
    powershell -ExecutionPolicy Bypass -File .\scripts\Install-SkillSentinelConsole.ps1
    powershell -ExecutionPolicy Bypass -File .\scripts\Scan-SkillSentinel.ps1 -Full
    powershell -ExecutionPolicy Bypass -File .\scripts\Scan-SkillSentinel.ps1 -Full -IncludeCaches
    powershell -ExecutionPolicy Bypass -File .\scripts\Update-SkillSentinel.ps1
    powershell -ExecutionPolicy Bypass -File .\scripts\Install-SkillSentinelWatcher.ps1
    powershell -ExecutionPolicy Bypass -File .\scripts\Start-SkillSentinelUI.ps1
    powershell -ExecutionPolicy Bypass -File .\scripts\Test-DockerPrerequisites.ps1

The local scan console provides buttons for a selected drive or all local drives, accepts dragged folders for one or more skills/plugins, and accepts one GitHub repository URL per line. GitHub repositories are cloned only into a private temporary staging directory with Git hooks and the `file` transport disabled; they are scanned and removed afterwards, never installed.

Double-click `Launch-SkillSentinelUI.cmd` to open the console without entering a command.

For a first installation, double-click `Install-SkillSentinel.cmd`. It validates or installs approved engines, enables the immediate watcher, and creates a `Skill Sentinel` shortcut on the current user's desktop. Use `Install-SkillSentinelConsole.ps1 -Update` to refresh engines deliberately.

`Test-DockerPrerequisites.ps1` is read-only. It checks Windows build, system-drive capacity, WSL generation, and the Windows features required by the WSL2 backend before a Docker Desktop installation attempt.

The immediate watcher observes the real Codex skill/plugin and DSH-profile install folders. After a newly installed or changed target settles for 12 seconds, it scans that target alone; it does not wait for the weekly check. It starts when you log in. The installer first attempts a Task Scheduler registration and falls back to the current-user startup registry entry if Windows denies scheduled-task creation. The watcher scans after filesystem writes complete, so it is a detection layer rather than a pre-install execution blocker.

Docker Desktop is required for ClawScan's default isolated runtime. Cisco, skill-audit, and OSV-Scanner can run locally without Docker. If Docker is unavailable, the report labels ClawScan unavailable rather than reducing the other checks silently. Large Codex plugin caches are opt-in through IncludeCaches so a weekly local scan does not stall; use that mode after Docker is running for the isolated ClawScan pass. Scanner binaries live in C:\SkillSentinelRuntime by default, so long Python dependency paths remain below Windows limits; each validated version stays in its own immutable directory and only active.json changes, avoiding broken Windows virtual-environment launchers. Set SKILL_SENTINEL_RUNTIME to move this private runtime.

## Privacy and offline behavior

The scanner passes local filesystem paths to its engines only. Optional cloud, LLM, VirusTotal, and AI Defense features are not enabled. The report formatter strips the user home path and excludes source file contents, .env values, sessions, and cookies. Existing installed versions remain usable when an update fetch or validation fails.

## Removal

Delete this skill-sentinel directory. It does not modify a Codex skill, a DSH profile, or their package state. Remove the weekly Codex heartbeat separately if you no longer want scheduled checks. To remove the immediate watcher, delete the `SkillSentinelImmediateScan` value under `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run` (or its Task Scheduler task if Windows allowed that registration).

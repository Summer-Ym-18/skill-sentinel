# Local Scan Console Design

## Goal

Provide a Windows-native local console for Skill Sentinel that can scan selected folders, dragged skill/plugin folders, one or more local drives, or one or more GitHub repositories without executing target code or installing the downloaded project.

## Docker installation finding

The local Docker Desktop installer log records two completed extractions and sufficient disk capacity, followed by the internal installer returning status `4294967291` after being launched with `--backend=wsl-2`. Windows is 10 Pro build 19045, which is supported in principle, but the installed inbox WSL command exposes only legacy help and does not support `wsl --version`. The delivery must therefore keep ClawScan unavailable until Docker and modern WSL are independently repaired; it must not claim host execution is an equivalent replacement.

## Architecture

The console is a PowerShell WinForms application. It never receives source content over a network and only invokes the existing scanner entry points with filesystem paths. A selected folder or drive is sent to `Scan-SkillSentinel.ps1 -TargetPath`; the core scanner invokes approved engines on every explicit target and does not write an explicit scan into the normal install baseline.

For GitHub, `Scan-GitHubSkillSentinel.ps1` accepts only canonical public `https://github.com/<owner>/<repo>` URLs. It uses Git with hooks disabled and the file protocol disabled to clone into a per-run private staging directory, scans that staging directory, and removes it afterwards. A GitHub scan is an audit-only download: it does not copy the repository into Codex/DSH and does not execute project code.

## Console controls

- **All local drives**: scans each ready fixed/removable filesystem drive.
- **Selected drive**: scans the drive selected in the drive list.
- **Add folder**: adds a directory; multiple folders can be added through drag-and-drop.
- **GitHub links**: accepts newline-separated repository links and scans each separately.
- **Open latest report**: opens the sanitized HTML report after a job completes.

All jobs run on a background PowerShell pipeline so the interface stays responsive. The console provides the report path, finished state, and any error text, but raw scanner outputs stay in the private runtime directory.

## Error handling and boundaries

The console rejects non-directory drops, unavailable drives, non-GitHub URLs, credentials, query strings, fragments, and repository paths that are not exactly an owner/repository pair. It serializes scan jobs in the interface. Full-disk scans can be long and may return access-denied findings from the underlying scanners; that is reported rather than treated as a clean result.

## Tests

Tests must prove that an explicit target invokes engine orchestration instead of merely emitting a report, that invalid GitHub links are rejected before Git is called, and that the UI script supports a display-free smoke test. Existing report, inventory, update, and watcher tests continue to run.

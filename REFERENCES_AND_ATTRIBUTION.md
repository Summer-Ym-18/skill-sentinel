# References and attribution

This page records what Skill Sentinel uses, how it uses it, and what it does not claim to use. It makes technical and license boundaries reviewable.

## Meaning of “integration” in this project

Skill Sentinel integrates upstream scanners by downloading their published packages or release assets, validating their executable entry points, and calling their documented command-line interfaces. The repository does not vendor, copy, or modify upstream scanner source code.

The project-owned layer contains PowerShell orchestration, target discovery, directory fingerprints, report sanitization, GitHub staging, a bilingual Windows UI, installer scripts, watcher registration, and tests.

## Upstream tools called by Skill Sentinel

| Project | Source | Installation route | Command called | Scope in Skill Sentinel | Upstream license |
| --- | --- | --- | --- | --- | --- |
| Cisco AI Skill Scanner | [cisco-ai-defense/skill-scanner](https://github.com/cisco-ai-defense/skill-scanner) | Python package `cisco-ai-skill-scanner` | `skill-scanner` | Static scanning of explicit targets and discovered target groups | Apache-2.0 |
| skill-audit | [dawalama/skill-audit](https://github.com/dawalama/skill-audit) | Python package `ai-skill-audit` | `ai-skill-audit` | Security-focused audit of target content and configuration | MIT |
| OSV-Scanner | [google/osv-scanner](https://github.com/google/osv-scanner) | Official GitHub Release asset | `osv-scanner.exe` | Offline vulnerability scan of source trees, excluding `node_modules` | Apache-2.0 |
| ClawScan | [openclaw/clawscan](https://github.com/openclaw/clawscan) | npm package `@openclaw/clawscan` | `clawscan` | Optional Docker-backed multi-scanner run | MIT |

The allow-list is stored in [`config/upstreams.json`](config/upstreams.json). During installation, Skill Sentinel checks that each configured command responds to `--help`. It stores the verified source list locally in `runtime/active.json`; the file is ignored by Git because it describes a specific machine and installation time.

## Code and behavior created in this repository

| Area | Repository-owned implementation |
| --- | --- |
| Target discovery | Finds Codex Skills, Codex plugins, and DSH profiles; computes directory fingerprints for change detection |
| Immediate scanning | Uses `FileSystemWatcher`, a 12s debounce period, and a process mutex to scan changed top-level components |
| Scheduled fallback | Attempts a logon task first, then uses a current-user startup entry when task registration fails |
| GitHub repository scanning | Validates public HTTPS GitHub URLs, performs a shallow clone with Hooks disabled and `file` protocol denied, scans the staging directory, then deletes only the verified temporary checkout |
| Report handling | Stores raw engine output under a private runtime directory and writes sanitized JSON, SARIF, Markdown, and HTML summaries |
| User interface | Provides Chinese and English controls for local targets, drives, multiple folders, and GitHub repository URLs |
| Engine lifecycle | Stages approved engine updates and promotes a validated version manifest only after installation checks |

## What this repository does not integrate

The following sources were researched as candidates in the broader conversation but are not part of this codebase:

- Ozon seller automation and product-listing projects
- Pinduoduo automation projects
- Marketplace-specific browser automation, store credentials, order handling, pricing, or publishing logic

They are excluded because Skill Sentinel focuses on local security inspection. The project does not authenticate to e-commerce platforms, control seller dashboards, process orders, or transmit business data.

## License and update responsibilities

Each upstream tool remains subject to its own license, release process, security policy, and behavior. Skill Sentinel's MIT license covers only this repository's original code and documentation. Installing an engine fetches it from the configured upstream route; it does not relicense that engine.

Before updating an upstream, review the project, release notes, package identity, license, and checksum or signature information available from that upstream. After updating, run `tests/Run-Tests.ps1 -Case All` and scan the installed engine set before relying on it.

## Security limitations

An upstream scanner can fail, return incomplete results, or become unavailable. A successful exit code does not prove a target is harmless. Review nonzero exit codes, high-severity findings, unfamiliar network behavior, credential access, persistence mechanisms, and any request to bypass platform controls before installation.

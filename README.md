# Skill Sentinel

> 为 Codex Skills、插件和 DeepSeek Harness（DSH）配置提供本地优先的安全检查工作台。

[![Platform](https://img.shields.io/badge/platform-Windows-0078D4?logo=windows&logoColor=white)](https://www.microsoft.com/windows)
[![Privacy](https://img.shields.io/badge/privacy-local--first-2ea44f)](SECURITY.md)
[![Target code](https://img.shields.io/badge/target%20code-never%20executed-brightgreen)](SECURITY.md)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

Skill Sentinel 在 Windows 上把多个成熟的开源安全扫描器组织成一条可重复、可审计的检查流程。你可以扫描已安装的 AI Skill、插件、DSH 配置、选定文件夹或公开 GitHub 仓库。扫描器分析文件内容，不执行被扫描项目的代码，也不会自动启用、删除或“修复”插件。

## 这个项目解决什么问题

AI 自动化组件安装方便，但其指令、脚本、依赖和 MCP 配置可能包含危险行为。单靠安装前人工阅读，难以覆盖新增文件、依赖漏洞和安装后的变更。

Skill Sentinel 处理以下场景：

- **安装后立即检查**：监视 `%USERPROFILE%\.codex\skills`、`%USERPROFILE%\.codex\plugins` 和 `%USERPROFILE%\.dsh\profiles`。文件变更稳定 12s 后，扫描受影响的顶层组件
- **按需检查本地内容**：从界面拖入一个或多个文件夹，选择单个盘符，或扫描所有本地盘符
- **先审查公开 GitHub 仓库**：只接受标准的 `https://github.com/owner/repo` 地址，将仓库浅克隆到私有暂存目录后扫描，再删除暂存副本
- **持续复查**：基线指纹只让已变化的已安装目标进入常规扫描；完整扫描可手动触发
- **可读的结果**：每次扫描生成 JSON、SARIF、Markdown 和 HTML 摘要。公开摘要会隐藏本机根路径，原始引擎证据留在未提交的运行目录

## 工作方式

Skill Sentinel 本身是 PowerShell 编排层，不是杀毒软件。它发现目标、调用上游扫描器、记录引擎状态并清理临时仓库。

```text
已安装组件 / 本地目录 / GitHub 公开仓库
                    │
                    ▼
      指纹、白名单校验、私有暂存与安全克隆
                    │
                    ▼
 Cisco AI Skill Scanner | skill-audit | OSV-Scanner | ClawScan（可选）
                    │
                    ▼
    已净化的 JSON / SARIF / Markdown / HTML 报告
                    │
                    ▼
            人工复核与后续处置
```

| 组件 | 负责内容 | 不做什么 |
| --- | --- | --- |
| `Inventory-SkillSentinel.ps1` | 发现 Codex 与 DSH 目标，并计算目录指纹 | 不执行目标文件 |
| `Watch-SkillSentinel.ps1` | 监听安装目录变更，并以 12s 防抖触发扫描 | 不删除或停用组件 |
| `Scan-SkillSentinel.ps1` | 调用扫描器、写入私有原始证据和净化摘要 | 不把“扫描通过”等同于绝对安全 |
| `Scan-GitHubSkillSentinel.ps1` | 验证 GitHub URL，使用浅克隆、禁用 Hooks 和 `file` 协议的方式暂存后扫描 | 不安装或运行克隆仓库 |
| `Start-SkillSentinelUI.ps1` | 提供中英双语的本地扫描控制台 | 不上传扫描目标或报告 |
| `Update-SkillSentinel.ps1` | 更新已批准的扫描引擎，并在验证后切换版本清单 | 不静默接纳未知上游来源 |

## 安全边界

这个工具强调减少风险，而不是承诺发现每个威胁。

- **不会执行目标代码**：扫描只调用已批准的扫描器，不运行被检查 Skill、插件或仓库的安装脚本
- **不会自动修复**：高危、严重或非零退出码都需要人工复核。工具不自动删除文件、修改插件或调整系统安全设置
- **GitHub 暂存有隔离限制**：公开仓库使用浅克隆，禁用 Git hooks，并禁止 `file` 协议；扫描后清理暂存目录
- **报告默认去敏**：公开报告不记录用户主目录，且 `.env`、会话、Cookie、源代码内容和原始引擎输出不进入 Git
- **Docker 是可选隔离层**：Docker Desktop 不可用时，ClawScan 显示为 `unavailable`，不会在主机上偷偷降级运行
- **结果不是安全保证**：恶意内容可能绕过静态规则，依赖数据库也可能不完整。安装或授权前仍应审阅高风险发现

详细的数据处理、报告位置和漏洞披露方式见 [安全政策](SECURITY.md)。

## 参考与融合说明

“融合”在本项目中指**受控编排多个上游工具的结果**，不是把它们的源代码复制进本仓库。Skill Sentinel 的 PowerShell 脚本、桌面界面、目录监听、GitHub 暂存、报告净化、测试和安装流程均在本仓库维护。

下表列出已接入的上游项目及其实际职责：

| 上游项目 | 实际接入方式 | 用途 | 许可证 |
| --- | --- | --- | --- |
| [Cisco AI Skill Scanner](https://github.com/cisco-ai-defense/skill-scanner) | 通过 Python 包 `cisco-ai-skill-scanner` 安装，调用 `skill-scanner` | 对 Skill 与插件目录执行静态风险分析 | Apache-2.0 |
| [skill-audit](https://github.com/dawalama/skill-audit) | 通过 Python 包 `ai-skill-audit` 安装，调用 `ai-skill-audit` | 审查指令、敏感信息和 MCP 配置相关风险 | MIT |
| [OSV-Scanner](https://github.com/google/osv-scanner) | 从其 GitHub Release 获取并调用 `osv-scanner.exe` | 离线依赖漏洞扫描，默认排除 `node_modules` | Apache-2.0 |
| [ClawScan](https://github.com/openclaw/clawscan) | 通过 npm 包 `@openclaw/clawscan` 安装，调用 `clawscan` | Docker 可用时提供隔离的多扫描器编排 | MIT |

`config/upstreams.json` 是唯一的上游允许清单，记录仓库、包名、调用命令、安装器和许可证。安装器验证每个工具的 `--help`，并把已验证版本记录到本地 `runtime/active.json`。该运行清单不提交到 Git。

本项目不包含任何业务平台自动化代码。它聚焦于在安装或启用 AI 自动化组件前审查其本地风险。完整的归属、许可证和未纳入范围说明见 [参考与归属](REFERENCES_AND_ATTRIBUTION.md)。

## 安装与首次运行

安装前请确认：Windows、PowerShell、Git 和网络可用。若要使用 ClawScan，还需要 Docker Desktop。

1. 克隆或下载本仓库
2. 双击 `Install-SkillSentinel.cmd`
3. 让安装器下载并验证允许清单中的扫描引擎
4. 从桌面快捷方式 **Skill Sentinel** 打开中英双语控制台

安装器会注册安装后扫描监视器和每周更新后扫描任务。每周任务默认在周日 03:00 执行，先更新允许清单中的扫描引擎，再扫描已安装目标。若任务计划程序注册被拒绝，当前用户启动项会在每次登录时检查上次成功运行时间，满 7 天才执行；互斥锁会避免重复启动。

```powershell
# 检查 Docker / WSL 前置条件，不修改系统
powershell -ExecutionPolicy Bypass -File .\scripts\Test-DockerPrerequisites.ps1

# 更新允许清单中的扫描引擎
powershell -ExecutionPolicy Bypass -File .\scripts\Install-SkillSentinelConsole.ps1 -Update

# 运行本地回归测试
powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case All
```

## 使用扫描控制台

| 目标 | 操作 |
| --- | --- |
| 新下载的 Skill 或插件 | 拖入其文件夹，然后点击“扫描目标列表” |
| 多个插件 | 连续拖入多个文件夹，然后扫描 |
| 单个盘符或所有本地盘符 | 在界面选择对应扫描范围 |
| 公开 GitHub 仓库 | 每行粘贴一个 `https://github.com/owner/repo` 地址，然后点击“隔离下载并扫描” |
| 最新结果 | 扫描完成后点击“打开最新报告” |

全盘扫描可能耗时较长。权限拒绝、网络失败或缺少 Docker 会明确写入报告，不会显示为“安全”。

## 报告与状态含义

每个引擎会产生一个状态：

| 状态 | 含义 | 你应当做什么 |
| --- | --- | --- |
| `completed` | 引擎以退出码 0 完成 | 阅读发现与摘要，不把它当作安全保证 |
| `not-applicable` | 目标不含该引擎可分析的内容，例如没有依赖清单或 Skill 指令 | 这是范围信息，不是“安全”结论 |
| `needs-review` | 引擎返回非零退出码或需要人工判断 | 查看私有原始证据，必要时隔离目标 |
| `unavailable` | 引擎、依赖或 Docker 不可用 | 修复前置条件后重扫 |

## 项目结构

```text
scripts/                 PowerShell 核心、安装器、监视器和扫描控制台
config/upstreams.json    扫描引擎的允许清单与许可证信息
config/targets.json      已知扫描目标配置
tests/                   不执行目标代码的回归测试
reports/                 仅保留占位文件，真实报告不提交
runtime/                 仅保留占位文件，原始证据与运行状态不提交
REFERENCES_AND_ATTRIBUTION.md  上游归属、融合范围和未纳入范围
```

## 贡献与支持

欢迎提交可复现的问题、Windows 兼容性反馈、文档改进和范围清晰的 Pull Request。提交前运行完整测试，并且不要在 Issue、日志或 Pull Request 中上传令牌、Cookie、`.env` 文件或原始扫描输出。

请阅读 [贡献指南](CONTRIBUTING.md)、[安全政策](SECURITY.md) 和 [MIT License](LICENSE)。如果它帮助你在安装 AI 自动化组件前发现风险，欢迎点 Star 并分享给需要的人。

## English summary

Skill Sentinel is a Windows-first, local-first security workbench for Codex skills, plugins, and DeepSeek Harness profiles. It orchestrates four separately distributed, open-source scanners. It does not vendor or execute their code, and it never executes a scan target. Read [References and attribution](REFERENCES_AND_ATTRIBUTION.md) for the exact integration, licenses, and non-goals.

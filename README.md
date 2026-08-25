# Skill Sentinel

> 给 AI Skill、插件和自动化配置的一道本地安全检查门。  
> A local-first security workbench for AI skills, plugins, and automation profiles.

![Platform](https://img.shields.io/badge/platform-Windows-0078D4?logo=windows&logoColor=white)
![Privacy](https://img.shields.io/badge/privacy-local--first-2ea44f)
![Execution](https://img.shields.io/badge/target%20code-never%20executed-brightgreen)
![License](https://img.shields.io/badge/license-MIT-blue)

AI Skill 与插件很方便，也值得在安装前后被认真检查。Skill Sentinel 把成熟的开源扫描器组织成可重复、可审计的本地工作流：它不执行被扫描代码、不安装 GitHub 下载的项目、不自动启用或删除插件。

## 为什么它值得存在

- **安装后立刻检查**：监控 Codex Skill/插件和 DeepSeek Harness（DSH）配置目录；变更稳定后自动扫描，而不是等到每周。
- **扫描你真正关心的对象**：界面支持全部本地盘、指定磁盘、拖拽多个文件夹，以及每行一个的 GitHub 公开仓库链接。
- **GitHub 链接不等于安装**：仓库进入私有暂存目录，禁用 Git hooks 与 `file` 协议后进行静态扫描，随后删除。
- **多引擎，而非自制规则**：整合 Cisco AI Skill Scanner、skill-audit、OSV-Scanner 和可选的 Docker 隔离 ClawScan。
- **隐私优先**：原始证据只留在私有运行目录；用户报告会隐藏主目录并排除源代码、`.env`、会话和 Cookie 内容。
- **中文 / English**：本地扫描台以中英双语显示，桌面快捷方式无黑框启动。

## 快速开始

1. 下载或克隆此仓库。
2. 双击 `Install-SkillSentinel.cmd`。
3. 桌面会出现 **Skill Sentinel** 快捷方式；双击打开扫描台。

安装器会验证扫描引擎、启用安装后即时监控，并创建无控制台黑框的桌面快捷方式。首次安装需要网络来下载已批准的扫描引擎。

```powershell
# 只检查 Docker / WSL 前置条件，不改动系统
powershell -ExecutionPolicy Bypass -File .\scripts\Test-DockerPrerequisites.ps1

# 有意刷新扫描引擎
powershell -ExecutionPolicy Bypass -File .\scripts\Install-SkillSentinelConsole.ps1 -Update

# 运行完整的本地回归测试
powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case All
```

## 扫描台怎么用

| 你的目标 | 在界面中怎么做 |
| --- | --- |
| 检查一个新下载的 Skill 或插件 | 拖入其文件夹，点击“扫描目标列表” |
| 检查多个插件 | 连续拖入多个文件夹，再扫描 |
| 检查一个盘或全部本地盘 | 选择磁盘，或点击“扫描全部本地盘” |
| 先审查 GitHub 项目 | 每行粘贴一个 `https://github.com/owner/repo`，点击“隔离下载并扫描” |
| 阅读结果 | 扫描完成后点击“打开最新报告” |

全盘扫描可能耗时较长，并会如实报告权限拒绝或扫描器不可用的状态；这些状态不会被伪装成“安全”。

## 安全模型与边界

Skill Sentinel 是**静态分析编排层**，不是杀毒软件，也不能保证发现每一种风险。高危或严重发现必须由人复核。它刻意不做自动修复：面对不受信任的代码，自动“修复”可能比报告本身更危险。

| 引擎 | 用途 | 运行方式 |
| --- | --- | --- |
| [Cisco AI Skill Scanner](https://github.com/cisco-ai-defense/skill-scanner) | Skill / 插件静态分析 | 本地 |
| [skill-audit](https://github.com/dawalama/skill-audit) | 指令、秘密和 MCP 配置审计 | 本地 |
| [OSV-Scanner](https://github.com/google/osv-scanner) | 依赖漏洞分析 | 本地离线模式 |
| [ClawScan](https://github.com/openclaw/clawscan) | 多扫描器隔离编排 | 需要 Docker |

Docker 不可用时，ClawScan 会明确标记为不可用，不会静默降级为非隔离执行。`Test-DockerPrerequisites.ps1` 可在安装 Docker Desktop 前检查 Windows、磁盘、WSL 和系统功能状态。

## 项目结构

```text
scripts/                 PowerShell 核心、安装器和中英双语扫描台
config/upstreams.json    允许下载的扫描引擎上游清单
tests/                   无需执行目标代码的回归测试
reports/                 已净化的用户报告（不纳入 Git）
runtime/                 仅保留占位文件；真实运行数据不纳入 Git
```

## 贡献与反馈

欢迎提交可复现的问题、Windows 兼容性反馈、文档改进和小而清晰的 Pull Request。提交前请运行完整测试，并不要在 issue、日志或 PR 中上传令牌、Cookie、`.env` 文件或原始扫描输出。

如果它帮你避开了一次风险，欢迎点一个 Star；也欢迎把它分享给同样在使用 AI 自动化的人。

请阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 和 [SECURITY.md](SECURITY.md)。本项目使用 [MIT License](LICENSE)。

---

## English summary

Skill Sentinel is a Windows-first, local-first security workbench for AI skills, plugins, and DSH profiles. It scans changed installed targets, selected folders or drives, and public GitHub repositories staged in a private temporary directory. Target code is never executed, staged repositories are never installed, and the tool does not automatically enable, remove, or “repair” plugins.

Run `Install-SkillSentinel.cmd` for the one-click installer, then open the desktop shortcut. See the Chinese sections above for the complete workflow and exact security boundaries.

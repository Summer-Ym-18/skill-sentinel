# Skill Sentinel 设计

## 目标

Skill Sentinel 是一套本地、离线优先的安全扫描部署。它定期检查已安装的 Codex skills、Codex 插件，以及 DeepSeek Harness (DSH) profile 插件，发现新出现的提示注入、秘密泄露、数据外发、危险安装钩子、恶意依赖和持久化行为。

它不训练模型、不向模型或第三方云服务上传待审内容、不执行目标 skill/plugin 代码，也不自动删除文件。它不是新的检测引擎：所有安全结论均来自成熟开源扫描器的原始报告。

## 上游扫描器

| 组件 | 职责 | 许可 | 运行方式 |
| --- | --- | --- | --- |
| OpenClaw ClawScan | 多扫描器调度、Docker 隔离、结果包与基准 | MIT | 主调度器 |
| Cisco Skill Scanner | 代码、提示注入、外发、数据流和签名分析 | Apache-2.0 | 经 ClawScan 调用 |
| skill-audit | SKILL.md、MCP 配置、密钥和危险命令分析 | MIT | 并行 CLI 扫描 |
| OSV-Scanner | npm、pnpm、Python 等依赖漏洞 | Apache-2.0 | 并行 CLI 扫描 |

不启用需要 LLM API、VirusTotal、Cisco 云端或其他远程分析服务的选项。ClawScan 的 Docker runtime 是唯一的扫描器隔离执行环境。

## 扫描目标发现

### Codex

- `$CODEX_HOME/skills`，默认 `%USERPROFILE%/.codex/skills`；
- `$CODEX_HOME/plugins` 下的安装信息、缓存、bundle、manifest、MCP 配置和依赖清单；
- 当前 workspace 的 `.agents/skills`、`.codex` 和明确声明的项目级 skill 目录。

### DeepSeek Harness

- `$DSH_HOME/profiles/*`，默认 `%USERPROFILE%/.dsh/profiles/*`；
- 每个 profile 的 `package.json`、锁文件、`node_modules` 中已解析的插件 manifest；
- `dsh.profile.bundles` 所列 bundle 及其 `cordis.patch.yml`；
- profile 与 home 级 `cordis.patch.yml`，以及 `dsh --profile <name> --dump-config` 的不启动配置展开结果。

发现层只收集目标路径和元数据；不定义安全规则。所有目标均作为目录交给上述扫描器。

## 执行与风险决策

1. 计算目标文件的 SHA-256 清单，并与上一次扫描基线比较。
2. 对变更目标或首次发现目标运行 ClawScan（Cisco + 内置静态扫描）、skill-audit 和 OSV-Scanner。
3. 将各引擎的 JSON/SARIF 原始结果原样归档；汇总器只映射来源、严重级别、文件和证据，不修改检测结论。
4. 生成 `critical`、`high`、`medium`、`low`、`clean` 五档总览。任一引擎的 Critical/High 都会使目标进入“人工复核”；没有自动信任或自动卸载动作。
5. 例外记录需要目标哈希、原因、到期日和人工确认时间；目标内容一变，例外即失效。

结果输出为 JSON、SARIF 和简洁 HTML/Markdown 摘要。默认只报告新风险、风险升级、扫描器失败和已解决项。

## 每周更新与回滚

每周一 09:00（Asia/Shanghai）运行一次 Codex heartbeat automation：

1. 从固定的四个 GitHub owner/repository 拉取 tag/release 元数据；不接受重定向后的新来源或未列入清单的扫描器。
2. 将候选版本下载/构建到隔离的 `candidate` 目录；活动版本保持不变。
3. 使用 ClawScan 公开基准与各上游项目自带测试，验证候选扫描器；同时以已知恶意 skill fixture 验证至少一个高危发现仍被命中。
4. 成功才原子切换版本清单；任何下载、验证或测试失败都保留最后一个可用版本并报告失败。
5. 使用活动版本扫描已发现的 Codex/DSH 目标，保存差异报告。

“优化”只意味着采用上游已发布的成熟引擎、规则和修复，并用基准验证；系统不会让模型自行生成安全规则、改写扫描器源码或自动放宽阈值。

## 文件布局

```text
skill-sentinel/
  config/             # 固定上游来源、版本锁、扫描路径、例外记录
  engines/            # ClawScan 与其他上游扫描器的活动版本
  candidate/          # 周更新候选；验证失败后保留证据并清理可执行物
  runtime/            # Docker 挂载、临时展开和 DSH dump（不含账号秘密）
  reports/            # 时间戳 JSON、SARIF、HTML/Markdown 摘要
  baseline/           # 目标 SHA-256 基线
  docs/               # 本设计和使用说明
```

Windows 用户秘密、Codex 凭据、DSH session、浏览器 profile、`.env` 原文和 token 不会复制到本目录或报告。报告中的秘密匹配只保存规则名、文件路径、行号和掩码证据。

## 非目标

- 不运行目标 plugin 或 skill；
- 不登录 Codex、DSH、浏览器或第三方服务；
- 不上传扫描目标；
- 不自动卸载、删除、更新被扫描的 skill/plugin；
- 不使用 LLM 作为扫描判断器。

## 验收与测试

- 空目录、干净的 Codex skill、带提示注入的 skill、读取密钥并外发的脚本、base64 混淆 payload、包含漏洞依赖的 DSH plugin 各有固定测试用例；
- DSH profile 的 bundle patch 和用户 patch 均在报告中出现；
- 目标不变时第二次运行仅生成“无变化”结果；
- 任何上游更新测试失败时活动版本不变；
- 断网时使用现有活动版本完成本地扫描，并把更新状态记为失败。

## 需要的系统条件

- Windows 上的 Docker Desktop（ClawScan 隔离运行时）；
- Node.js、Python 和 Git；
- DSH 已安装时可选的 `dsh` CLI，用于 `--dump-config`；缺失时仍扫描 profile 文件，并报告“运行时配置展开不可用”。


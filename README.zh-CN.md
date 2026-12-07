# PSPilot

PSPilot 是面向 AI 编程助手的开源 PowerShell Skill，也提供 Codex 本地插件。Skill 帮助助手选择适合当前 Shell 的写法，诊断引号和编码问题，并核对外部程序收到的参数与退出码。完整 Codex 插件提供原生 AST 校验器、五个只读 MCP 工具和可选 Hooks。执行命令时沿用当前宿主的工作目录、沙箱和审批规则。[MIT 许可证](LICENSE)

[English README](README.md)

## 从跨宿主 Skill 开始

同一份 `powershell-expert/` 目录可用于 Claude Code、DeepSeek Harness、Codex、GitHub Copilot、Antigravity，以及其他支持 Agent Skills 格式的宿主。没有 Skill 加载器时，可以让 Agent 直接读取本地 `SKILL.md`。实跑示例需要当前执行环境具备 PowerShell。[安装路径](#5-仅使用-skill) · [Agent Skills 规范](https://agentskills.io/specification)

优先处理看起来成功的错误。PowerShell 5.1 传给 Python 的 JSON 可能已丢失引号，但 Python 仍返回 `0`。脚本可以退出 `23`，外层启动器却报告 `0`。文本也可能在读取成功后已经乱码。Skill 引导 Agent 在参数接收端、退出码调用方或文件字节这一层核实，再按需读取一份参考。日常命令直接执行。[Skill 源码](plugins/pspilot/skills/powershell-expert/SKILL.md) · [复现并自动判定三个案例](docs/evaluation.md#portable-skill-evaluation)

## 功能清单

| 功能 | PSPilot 能做什么 |
| --- | --- |
| Shell 与环境探测 | PowerShell 探针报告当前进程、PowerShell 版本和 Edition、操作系统、工作目录、编码和指定命令的可用性。也可在 Git Bash、WSL Bash 和 CMD 的目标终端运行随附探针。 |
| PowerShell Skill | 指导助手处理字面路径、外部程序参数、退出码、编码、模块加载失败和执行工具的会话差异。 |
| 原生 AST 校验 | 调用 PowerShell 原生解析器报告语法错误及位置。附加规则检查路径被拆成多个参数、参数重复或拼写错误，以及部分 Shell 引号误用。 |
| Bash 语法误用提示 | 在 PowerShell 输入里识别 `export NAME=value`、Bash heredoc、标准输入重定向和续行等写法。启用命令发现时，也会检查 `grep` 等外部命令是否可用。 |
| PowerShell 版本兼容 | 针对 Windows PowerShell 5.1 提示部分 7.x 特性，包括 `&&` 和 `\|\|` 链式运算符、空合并运算符和 `ForEach-Object -Parallel`。独立模块可由 5.1 自身的解析器处理输入。 |
| 执行前风险提示 | 标记递归或大范围删除、批量覆盖、注册表和系统路径写入、提权、凭据输出，以及下载后立即执行等模式。 |
| 错误分类与恢复建议 | 识别解析失败、找不到命令、参数绑定失败、路径不存在、访问被拒、文件占用、编码错误、超时和非零退出码，并给出后续排查建议。 |
| 本地 stdio MCP | 提供环境探测、命令解析、校验、修复建议和诊断。后续请求可以复用分析进程，该进程启动时不加载 PowerShell Profile。 |
| 可选的 Codex Hooks | 用户在 Codex 中信任 Hook 后，可对一部分明确包装的 PowerShell 命令提供执行前后的诊断。 |

## 优化 Agent 的哪些工作

| Agent 的工作 | PSPilot 提供的帮助 |
| --- | --- |
| 选择正确的 Shell 语法 | 优先根据终端声明或探针结果判断。Windows 上的 PowerShell、Git Bash、WSL Bash 和 CMD 可以共存，各自有不同的路径、引号和环境变量规则。 |
| 生成复杂命令 | 遇到 `C:\Work Files\[draft].txt` 之类包含空格和方括号的路径，在支持的 Cmdlet 中使用 `-LiteralPath`。复杂多行命令或多层引号可以改用带参数的 `.ps1`。 |
| 分辨别名和外部程序 | 使用外部程序参数前，先确认 `curl` 等命令名会解析到什么。如果结果取决于目标会话的 PATH 或 Profile，在该终端中再次核实。 |
| 审查复杂或高风险操作 | 版本相关的语法用目标 PowerShell 解析器检查，修改前核实实际目标。可选的 Codex 插件还可在执行前提示已知问题。 |
| 定位错误并决定是否重试 | 立即记录外部程序的 `$LASTEXITCODE` 或确切的 PowerShell 错误 ID。用对应参考定位原因，确认有无部分副作用后再决定是否重试。 |
| 减少例行操作的额外步骤 | `git status` 这类简单命令直接交给当前 Agent 的终端工具。遇到具体的不确定性时，再使用相应指引。 |

可选校验器的组件测量见评估文档。要判断独立 Skill 是否带来收益，可以有无指引各跑一轮相同任务，独立检查输出字节和进程状态。[评估方法与限制](docs/evaluation.md)

第一版评测用例的首轮三题对照中，两组均通过全部任务。有指引组调用终端 5 次，无指引组 6 次。样本太小，暂时无法估计一般任务能节省多少开销。[结果与复现方式](docs/evaluation.md#initial-paired-run)

## 选择安装方式

| 路径 | 适用场景 | 可用能力 |
| --- | --- | --- |
| [安装发布 ZIP](#1-安装发布-zip) | 在多个 Codex 项目中使用 PSPilot | 完整插件，含已打包的 MCP Server、Skill 和可选 Hooks |
| [从源码构建](#2-从源码构建) | 修改、测试或打包 PSPilot | 本地构建的完整插件 |
| [按仓库启用插件](#3-按仓库启用插件) | 给团队的某个受信任仓库提供完整插件 | 通过仓库配置控制是否启用 |
| [单独注册 MCP Server](#4-单独注册-mcp-server) | 只需要五个只读分析工具 | 通过 stdio 连接发布版或本地构建的 MCP Server |
| [仅使用 Skill](#5-仅使用-skill) | 给仓库加入 PowerShell 工作指引 | Skill、参考资料和 Shell 探针 |
| [直接使用 PowerShell 模块](#6-直接使用-powershell-模块) | 从 PowerShell 或自动化脚本调用分析器 | 独立核心模块，无需 Codex 会话或 Node.js |

完整插件及独立 MCP 需要支持相应集成的 Codex、Node.js 20 或以上版本和 PowerShell 7。确认 Codex 进程的 PATH 可以找到 `node` 和 `pwsh`。如果刚调整过 PATH，重启桌面客户端后再检查工具。

```powershell
codex --version
node --version
pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
```

### 1. 安装发布 ZIP

1. 如果 GitHub Release 已提供 `PSPilot-2.1.0.zip`，从 **Assets** 下载并使用同名 `.sha256` 校验，再解压到带版本号的目录。打开解压后的 `PSPilot` 目录并保留它供 marketplace 使用。发布附件已包含 MCP Server。如果当前只有 GitHub 自动生成的源码压缩包，请走源码构建路线。
2. 先预览安装，再应用并确认显示的变更。

   ```powershell
   pwsh -NoProfile -File ./scripts/install.ps1
   pwsh -NoProfile -File ./scripts/install.ps1 -Apply
   ```

   [安装脚本](scripts/install.ps1)通过官方 CLI 登记 `pspilot-local` 并安装 `pspilot@pspilot-local`，会更新所选 Codex 用户的配置和插件托管缓存。如果装了多个 Codex 版本，可传入 `-Codex 'C:\Path To Codex\codex.exe'` 指定其中一个。[官方本地安装说明](https://developers.openai.com/plugins/build/plugins#install-a-local-plugin-manually)

3. **CLI**。打开新会话。用 `codex plugin list --marketplace pspilot-local --json` 确认插件登记，并在交互式 CLI 中用 `/mcp` 查看连接。可从技能选择器打开 `$pspilot:powershell-expert`，也可在提示词里直接写出该名称。
4. **桌面客户端**。重启客户端，在插件目录的 **PSPilot Local** 下找到 **PSPilot**。如果页面显示插件可用，可在插件目录安装或启用。随后打开新对话并选择 Skill。

升级时，将新版 ZIP 解压到新目录，从新目录运行安装脚本预览，再用 `-Apply -ReplaceMarketplace` 并确认显示的新旧目录。保留旧版目录，以便用相同参数从旧版重新安装。升级时 Codex 可能替换托管缓存。

卸载时先预览，再确认移除 PSPilot、对应的托管缓存和独立 marketplace 登记。

```powershell
pwsh -NoProfile -File ./scripts/uninstall.ps1
pwsh -NoProfile -File ./scripts/uninstall.ps1 -Apply
```

### 2. 从源码构建

在新检出的源码目录安装锁定的依赖并构建 MCP Server，然后预览和应用安装。

```powershell
npm.cmd ci --ignore-scripts
npm.cmd run build
pwsh -NoProfile -File ./scripts/install.ps1
pwsh -NoProfile -File ./scripts/install.ps1 -Apply
```

构建会生成 `plugins/pspilot/mcp-server/server.bundle.mjs`。开启新的 Codex 会话后，按 ZIP 路径中的方式使用 Skill 和 MCP 工具。构建后执行 `python ./scripts/package.py`，在 `dist/` 生成完整插件包、独立 Skill 包及其 SHA-256 文件。打包和 Python 冒烟测试需要 Python 3.10 或以上版本。

### 3. 按仓库启用插件

1. 将构建完成的 `plugins/pspilot/` 目录放到目标 Git 仓库下的同名路径，并将 [marketplace 清单](.agents/plugins/marketplace.json)放在仓库根目录的 `.agents/plugins/marketplace.json`。清单中的 `source.path` 相对仓库根目录解析。
2. 将下列配置并入仓库的 `.codex/config.toml`，然后在 Codex 中将仓库作为受信任的项目打开。

   ```toml
   [plugins."pspilot@pspilot-local"]
   enabled = true
   ```

3. 在该仓库启动新的 CLI 会话，或在桌面客户端中选择该仓库并打开新对话。会话启动时 Codex 可以刷新插件。此时可调用 `$pspilot:powershell-expert` 和随附的 MCP 工具。若仍只显示插件可用，可从插件目录的仓库 marketplace 安装后再开一个新会话。将 `enabled` 改成 `false` 可在该项目禁用插件。

如果仓库已有 marketplace，请将 PSPilot 条目合并到现有的 `plugins` 列表中，并在 `pspilot@<marketplace-name>` 中使用该清单的顶层名称。保留完整的插件目录，以便从安装副本正确加载 Skill、Hooks 和 MCP Server。[官方仓库级启用说明](https://developers.openai.com/plugins/build/plugins#enable-or-disable-a-plugin-for-a-repo)

### 4. 单独注册 MCP Server

使用已解压发布包里的 MCP Server，或先从源码构建。在 PSPilot 根目录用绝对路径注册。该方式会更新 Codex 用户级 MCP 配置。

```powershell
$server = (Resolve-Path -LiteralPath './plugins/pspilot/mcp-server/server.bundle.mjs').Path
codex mcp add pspilot -- node "$server"
codex mcp list
```

打开新的 Codex 会话，可以直接说“用 PSPilot 的 `resolve_command` 看一下 `curl` 会解析到什么”。CLI 中可用 `/mcp` 查看已连接的服务器。运行 `codex mcp remove pspilot` 可移除这个用户级配置条目。[官方 MCP 配置说明](https://learn.chatgpt.com/docs/extend/mcp?surface=cli)

如果只在一个项目中使用，可将下面的配置添加到受信任项目的 `.codex/config.toml`，并将路径改为实际 bundle 的绝对路径。此方式只加载 MCP 工具。

```toml
[mcp_servers.pspilot]
command = "node"
args = ["C:/Tools/PSPilot/plugins/pspilot/mcp-server/server.bundle.mjs"]
```

### 5. 仅使用 Skill

从源码或独立的 `PSPilot-Skill-<版本>.zip` 复制完整的 `powershell-expert/` 目录。保留与 `SKILL.md` 同级的 `references/` 和 `scripts/`。如果已发布的 ZIP 早于跨宿主版本，使用源码目录。[源码目录](plugins/pspilot/skills/powershell-expert)

| 宿主 | 将 `powershell-expert/` 放在项目的此目录下 | 查找或调用 |
| --- | --- | --- |
| Claude Code | `.claude/skills/` | `/powershell-expert`。[接入说明](plugins/pspilot/skills/powershell-expert/references/hosts/claude-code.md) |
| DeepSeek Harness | `.agents/skills/` 或 `.dsh/skills/` | 在 Skill 列表中查找 `powershell-expert`。[接入说明](plugins/pspilot/skills/powershell-expert/references/hosts/dsh.md) |
| Codex | `.agents/skills/` | 选择 `$powershell-expert`。[接入说明](plugins/pspilot/skills/powershell-expert/references/hosts/codex.md) |
| GitHub Copilot | `.github/skills/` | 在 VS Code 的 Agent Customizations 中查找。[接入说明](plugins/pspilot/skills/powershell-expert/references/hosts/copilot.md) |
| Antigravity | `.agents/skills/` | 在 IDE 的 Customizations 中查找，或在交互式 CLI 中使用 `/powershell-expert`。[接入说明](plugins/pspilot/skills/powershell-expert/references/hosts/antigravity.md) |

项目中只需在 `.agents/skills/` 放一份，即可供 DeepSeek Harness、Codex 和 Antigravity 共用。其他宿主的安装和手动加载方式见[接入说明索引](plugins/pspilot/skills/powershell-expert/references/hosts/index.md)。

#### 上下文开销估算

以下用 `o200k_base` 对源文本计数，未计入宿主附加的元数据。实际开销取决于模型和宿主。描述用于技能发现，选中技能后加载正文，参考页按需读取。

| 内容 | Token 数 |
| --- | ---: |
| 技能目录中的描述 | 32 |
| `SKILL.md` 正文 | 412 |
| 命令 / 进程 / 编码 | 500 / 1048 / 888 |
| 故障恢复 / 启动器 | 297 / 682 |
| 宿主索引 / Claude Code / DeepSeek Harness | 149 / 158 / 297 |
| Codex / GitHub Copilot / Antigravity | 378 / 191 / 191 |

可观测指标见[评测说明](docs/evaluation.md)。

### 6. 直接使用 PowerShell 模块

在源码或解压发布包的根目录，把模块导入要探测的 PowerShell 会话。使用 PowerShell 7 可调用 7.x 解析器，启动 Windows PowerShell 5.1 则可直接用 5.1 解析器检查命令。

```powershell
Import-Module ./plugins/pspilot/src/PSPilot.psm1
Get-PSPilotEnvironment -CommandNames git,curl,grep
Resolve-PSPilotCommand -Name curl
Test-PSPilotCommand 'Get-Item . && git status' -TargetVersion 5.1 | ConvertTo-Json -Depth 8
Get-PSPilotDiagnosis -ErrorId ParameterBindingException
```

## 使用 MCP 工具

启用完整插件后，可以在新的 Codex 对话里试一下。

> 用 `$pspilot:powershell-expert` 检查 `Get-Item . && git status` 在 Windows PowerShell 5.1 中是否兼容。解释检查结果并提供等效写法。这次只做静态分析。

| 工具 | 何时调用 | 参数示例 |
| --- | --- | --- |
| `detect_shell` | 查看分析进程的环境及指定命令是否可用。需要具体路径时传 `include_paths`。 | `{"command_names":["git","curl","grep"]}` |
| `validate_powershell` | 检查语法和规则提示。需要检查兼容性时传 `target_version`。 | `{"command":"Get-Item . && git status","target_version":"5.1"}` |
| `suggest_powershell` | 获取候选命令的针对性修复建议。 | `{"command":"mkdir -p build"}` |
| `resolve_command` | 查看无 Profile 的分析进程中，该名称对应的别名、Cmdlet、脚本和外部程序等候选项。 | `{"name":"curl"}` |
| `diagnose_error` | 根据错误 ID、退出码、超时标记或简短摘录分类。 | `{"error_id":"ParameterBindingException"}` |

`valid` 表示解析结果。`true` 表示解析成功，`false` 表示出现解析错误，`null` 表示已跳过分析。例如，7.x 解析器接受 `&&`，但在指定 5.1 为目标时会增加 `PS51_CHAIN` 提示。语法通过后仍可查看 `diagnostics`。`requires_confirmation` 用于提示需要审查的风险，实际命令可用性、运行结果与审批由目标终端和 Codex 决定。

MCP 分析进程启动时不加载 PowerShell Profile，并有自己的工作目录和 PATH。任务依赖实际终端环境时，请参考 [Shell 探针和命令示例](plugins/pspilot/skills/powershell-expert/references/commands.md)。向工具提交相关命令或错误摘录前，先移除凭据。

### 可选 Hooks

在 CLI 输入 `/hooks`，或在桌面客户端打开 **设置 → Hooks** 或选择 **审查 Hooks**。如需启用自动诊断，先审查并信任 PSPilot 的两个 Hook。它们适用于 `pwsh -Command "Get-Item ."` 这类明确包装的调用。由于 Codex 用 `Bash` 作为多种 Shell 的通用 Hook 工具名，PSPilot 会跳过无法识别为 PowerShell 包装命令的调用。Hooks 尚未受信任时，Skill 和 MCP 仍可使用。[官方 Hook 信任说明](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks)

## 验证本地构建

构建完成后，在项目根目录运行核心测试、MCP 和 Hook 集成测试，以及基准测试。

```powershell
pwsh -NoProfile -File ./tests/unit/run.ps1
powershell.exe -NoProfile -File ./tests/unit/run.ps1
npm.cmd test
python ./tests/integration/skill_examples.py
pwsh -NoProfile -File ./benchmarks/validate.ps1 -Iterations 10
node ./benchmarks/stdio.mjs 20
```

详见[架构设计](docs/architecture.md)、[验收与基准测试](docs/evaluation.md)、[已知限制与路线图](docs/roadmap.md)和[变更记录](CHANGELOG.md)。

## 参与贡献

欢迎用中文或英文提交案例。遇到可复现的失败、误报或漏报，请使用 GitHub 的 PowerShell 案例表单。安全漏洞通过私密渠道报告。[贡献指南](CONTRIBUTING.md) · [安全政策](SECURITY.md) · [发布流程](docs/releasing.md)

PSPilot 源码采用 MIT 许可证。完整插件的 `plugins/pspilot/THIRD-PARTY-NOTICES.txt` 汇总了随包分发的依赖许可证及声明。[许可证全文](LICENSE)

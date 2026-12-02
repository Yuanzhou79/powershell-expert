# PSPilot

PSPilot is an independent, open-source PowerShell Skill and local plugin for Codex on Windows. It helps an agent choose the right shell syntax, catch quoting and encoding problems, and verify results such as native arguments and exit codes. The full plugin adds a native AST validator, five read-only Model Context Protocol (MCP) tools, and optional Codex Hooks. Commands run through the native Codex terminal under its existing workdir, sandbox and approval rules. [MIT License](LICENSE)

[中文说明](README.zh-CN.md)

## Start with the 2.0 Skill

Download `PSPilot-Skill-2.0.0.zip` from the GitHub Release's **Assets**. Extract it and copy its `powershell-expert` folder into your repository's `.agents/skills/` directory. Open a new Codex chat or CLI session in that repository and select `$powershell-expert`. Try asking Codex to read a known UTF-8 file named `数据 [1].txt` by its literal path. This setup uses the native terminal and requires no Node.js, MCP server, or Hooks. If the Release assets are unavailable, copy the Skill directly from the source tree. [All installation paths](#choose-an-installation-path)

The 2.0 Skill focuses on incorrect results that a zero exit code can hide. Its task-specific references cover lost quotes in native arguments, exit codes changed by wrappers, file and stream encoding, module loading, search scope, and empty results. Routine commands use the terminal directly. [Skill source](plugins/pspilot/skills/powershell-expert/SKILL.md)

## Feature checklist

| Feature | What PSPilot does |
| --- | --- |
| Shell and environment discovery | The PowerShell probe reports the executing process, PowerShell version and edition, OS, current directory, encodings, and the availability of selected commands. Bundled probes inspect Git Bash, WSL Bash and CMD from the target terminal. |
| PowerShell Skill | Gives Codex guidance on literal Windows paths, explicit cmdlets, native executable arguments, object pipelines, here-strings, multiline scripts, and exit status handling. |
| Native AST validation | Uses PowerShell's parser to report invalid syntax and locations. Rule findings cover patterns such as split paths, duplicate or misspelled parameters and shell-specific quoting. |
| Bash-to-PowerShell guidance | Flags patterns such as `export NAME=value`, Bash heredocs, stdin redirection and line continuations in PowerShell input. It checks availability for Unix-style commands such as `grep` when discovery is enabled. |
| Version compatibility | Flags selected PowerShell 7 features when targeting Windows PowerShell 5.1, including pipeline chains, null coalescing and `ForEach-Object -Parallel`. The standalone module can use the 5.1 parser directly. |
| Risk review | Flags patterns such as recursive or broad deletions, bulk overwrites, registry and system-path writes, elevation, credential output and immediate execution of downloaded code. |
| Error classification | Classifies parser failures, command lookup failures, parameter binding errors, missing paths, access denials, locked files, encoding failures, timeouts and nonzero exit status. Returns focused recovery advice. |
| Local stdio MCP | Exposes environment inspection, command resolution, validation, suggestions and diagnostics as read-only tools. Warm requests reuse a profile-free PowerShell worker. |
| Optional Codex Hooks | Adds before-and-after diagnostics to a narrow set of explicitly wrapped PowerShell calls after the user trusts the hooks in Codex. |

## How it changes the agent's workflow

| Agent task | How PSPilot helps |
| --- | --- |
| Choose the right shell syntax | Start with the terminal's declared shell or probe that terminal. PowerShell, Git Bash, WSL Bash and CMD can coexist on Windows. Each has different quoting, path and environment-variable rules. |
| Draft a command that survives quoting | For paths such as `C:\Work Files\[draft].txt`, use `-LiteralPath` on supported cmdlets. Use a parameterized `.ps1` for substantial multiline commands or deeply nested quoting. |
| Decide whether a command name is safe to use | Resolve a name such as `curl` before applying native program flags. Check the candidates again in the target terminal when the session's profile or PATH matters. |
| Review complex or consequential commands | Use `validate_powershell` once for tricky quoting, cross-version scripts or a command with significant side effects. Use the reported line and rule ID to revise the candidate, then verify actual targets and permissions before native execution. |
| Recover after a failure | For a native executable, capture `$LASTEXITCODE` immediately. For PowerShell errors, use the exact error ID when available. Ask `diagnose_error` for a likely cause and next check. Retry only after addressing the cause and checking for partial side effects. |
| Keep routine work fast | Send straightforward commands such as `git status` straight to the native terminal. Use PSPilot where there is a concrete uncertainty to resolve. |

The [validation benchmarks](docs/evaluation.md) measured 8.33 ms median for in-process validation and 50.28 ms median for warm MCP validation on the tested Windows host. Agent-level changes in first-command success, retry counts, terminal calls and token usage await a live Codex A/B run. The report includes the [reproducible A/B runner](benchmarks/compare.py).

## Choose an installation path

| Path | Best for | What you get |
| --- | --- | --- |
| [Release ZIP](#1-install-the-release-zip) | Using PSPilot across your Codex projects | Skill, MCP tools and optional Hooks with the server already bundled |
| [Build from source](#2-build-from-source) | Editing, testing or packaging PSPilot | The same full plugin with a locally built bundle |
| [Repository marketplace](#3-enable-the-plugin-for-one-repository) | Sharing the full plugin with a team in one trusted repo | Project-scoped plugin enablement |
| [Standalone MCP](#4-register-only-the-mcp-server) | Adding just the five analysis tools to Codex | Direct stdio connection to a release or local build |
| [Skill only](#5-use-only-the-skill) | Adding PowerShell guidance to a repo | The Skill, references and shell probes |
| [Standalone PowerShell module](#6-use-the-powershell-module-directly) | Calling the analyzer from a PowerShell session or automation | The core analyzer without a Codex session or Node.js |

Full plugin and standalone MCP paths require Codex with the relevant integration, Node.js 20 or newer, and PowerShell 7. Codex must be able to find `node` and `pwsh` on its process PATH. If you changed PATH, restart the desktop app before checking the tools.

```powershell
codex --version
node --version
pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
```

### 1. Install the release ZIP

1. Download `PSPilot-2.0.0.zip` from the GitHub Release's **Assets**. Verify it with the adjacent `.sha256` file, extract it into a versioned folder, and open PowerShell in the extracted `PSPilot` directory. Keep that folder while the marketplace is registered. The named release asset includes the bundled server. The GitHub source archive follows the source build path.
2. Preview the installation, then apply it and review the confirmation.

   ```powershell
   pwsh -NoProfile -File ./scripts/install.ps1
   pwsh -NoProfile -File ./scripts/install.ps1 -Apply
   ```

   The [installer](scripts/install.ps1) registers `pspilot-local` and installs `pspilot@pspilot-local` through the official CLI. It updates the selected Codex user's configuration and managed plugin cache. If you have more than one Codex build, pass `-Codex 'C:\Path To Codex\codex.exe'` to select one. [Official local installation guide](https://developers.openai.com/plugins/build/plugins#install-a-local-plugin-manually)

3. **CLI** Start a new session. Verify the registration with `codex plugin list --marketplace pspilot-local --json` and the active connection with `/mcp` in the interactive CLI. Select `$pspilot:powershell-expert` in the skill picker or name it in the prompt.
4. **Desktop** Restart the app, open the Plugins directory, and find **PSPilot** under **PSPilot Local**. Open a new chat and select the Skill there. If the app shows the plugin as available, install or enable it through the Plugins directory.

For upgrades, extract the new release to a separate folder. Preview its installer, then apply with `-Apply -ReplaceMarketplace` and confirm the displayed change in source folders. Keep the previous release to roll back using the same flags from that folder. Codex may replace its managed cache during an upgrade.

To uninstall, preview and then confirm removal of the specific plugin, its managed cache and the dedicated marketplace registration.

```powershell
pwsh -NoProfile -File ./scripts/uninstall.ps1
pwsh -NoProfile -File ./scripts/uninstall.ps1 -Apply
```

### 2. Build from source

From a fresh source checkout, install the pinned dependencies and build the MCP bundle. Then preview and apply the same installer.

```powershell
npm.cmd ci --ignore-scripts
npm.cmd run build
pwsh -NoProfile -File ./scripts/install.ps1
pwsh -NoProfile -File ./scripts/install.ps1 -Apply
```

Start a new Codex session and use the Skill and MCP tools as in the ZIP path. The build writes `plugins/pspilot/mcp-server/server.bundle.mjs`. Run `python ./scripts/package.py` after building to create the full plugin and standalone Skill ZIPs and their SHA-256 files in `dist/`. Packaging and Python smoke tests require Python 3.10 or newer.

### 3. Enable the plugin for one repository

1. Put the built `plugins/pspilot/` folder at that path in the Git repository. Keep the [repository marketplace manifest](.agents/plugins/marketplace.json) at `.agents/plugins/marketplace.json` in the repo root. The marketplace resolves `source.path` from the repo root.
2. Add this block to the repo's `.codex/config.toml` and open the repository as a trusted project in Codex.

   ```toml
   [plugins."pspilot@pspilot-local"]
   enabled = true
   ```

3. Start a new CLI session in that repo or open a new desktop chat with the repo selected. Codex can refresh the plugin when the session starts. Use `$pspilot:powershell-expert` and the bundled MCP tools. If the plugin still appears as available, install it from the repo marketplace in the Plugins directory and open another session. Set `enabled = false` to disable the plugin for that project.

If the repo already has a marketplace, merge the PSPilot entry into its existing `plugins` list. Use that catalog's top-level name in `pspilot@<marketplace-name>`. Keep the full plugin folder together so its Skill, hooks and MCP bundle resolve from the installed copy. [Official repository enablement guide](https://developers.openai.com/plugins/build/plugins#enable-or-disable-a-plugin-for-a-repo)

### 4. Register only the MCP server

Use the bundled server from an extracted release or build it from source first. From the PSPilot root, register the server with an absolute path. This route updates the Codex user's MCP configuration.

```powershell
$server = (Resolve-Path -LiteralPath './plugins/pspilot/mcp-server/server.bundle.mjs').Path
codex mcp add pspilot -- node "$server"
codex mcp list
```

Open a new Codex session and ask it to use a specific tool, for example, “Use PSPilot's `resolve_command` to find out what `curl` resolves to.” In the CLI, `/mcp` shows active servers. To remove this user-level entry, run `codex mcp remove pspilot`. [Official MCP configuration guide](https://learn.chatgpt.com/docs/extend/mcp?surface=cli)

For a project-only MCP entry, put an equivalent table in that trusted project's `.codex/config.toml`. Substitute the absolute path to your bundle. This connects the tools without installing the Skill or the Hooks.

```toml
[mcp_servers.pspilot]
command = "node"
args = ["C:/Tools/PSPilot/plugins/pspilot/mcp-server/server.bundle.mjs"]
```

### 5. Use only the Skill

Copy the full [powershell-expert Skill folder](plugins/pspilot/skills/powershell-expert) from the source, `PSPilot-Skill-2.0.0.zip`, or the full release into the target repository as `.agents/skills/powershell-expert/`. Keep its `references/` and `scripts/` beside `SKILL.md`. Open a new session in that repository and choose `$powershell-expert` from the skill picker. [Official Skill discovery guide](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills)

### 6. Use the PowerShell module directly

From the PSPilot source or extracted release root, import the module in the PowerShell instance you want to inspect. Use PowerShell 7 for 7.x parsing, or launch Windows PowerShell 5.1 to parse with that runtime.

```powershell
Import-Module ./plugins/pspilot/src/PSPilot.psm1
Get-PSPilotEnvironment -CommandNames git,curl,grep
Resolve-PSPilotCommand -Name curl
Test-PSPilotCommand 'Get-Item . && git status' -TargetVersion 5.1 | ConvertTo-Json -Depth 8
Get-PSPilotDiagnosis -ErrorId ParameterBindingException
```

## Use the MCP tools

With the full plugin enabled, try this in a new Codex chat.

> Use `$pspilot:powershell-expert` to review `Get-Item . && git status` for Windows PowerShell 5.1. Explain the compatibility finding and suggest an equivalent command. Skip execution.

| Tool | When to call it | Example arguments |
| --- | --- | --- |
| `detect_shell` | Inspect the analysis process and a focused command inventory. Set `include_paths` when path values are needed. | `{"command_names":["git","curl","grep"]}` |
| `validate_powershell` | Check syntax and advisory findings. Add `target_version` for compatibility checks. | `{"command":"Get-Item . && git status","target_version":"5.1"}` |
| `suggest_powershell` | Get focused repair suggestions for a candidate. | `{"command":"mkdir -p build"}` |
| `resolve_command` | See the candidates for a command name in the profile-free observer. | `{"name":"curl"}` |
| `diagnose_error` | Classify a failure from its error ID, exit code, timeout flag or a short excerpt. | `{"error_id":"ParameterBindingException"}` |

`valid` reports what the parser found. `true` means the input parsed, `false` means a parse error, and `null` means analysis was skipped. For example, the 7.x parser accepts `&&`, while a 5.1 target adds a `PS51_CHAIN` warning. Review `diagnostics` even when syntax passes. `requires_confirmation` flags a risk for review. Availability, runtime behavior, and the approval decision depend on the target terminal and Codex.

The MCP worker starts without a PowerShell profile and has its own workdir and PATH. For a task that depends on the live terminal, use the [shell probes and command patterns](plugins/pspilot/skills/powershell-expert/references/commands.md). Submit only the relevant command or error excerpt, with credentials removed.

### Optional Hooks

In the CLI, open `/hooks`. In the desktop app, open **Settings → Hooks** or select **Review hooks**. Review PSPilot's two handlers and trust them if you want advisory feedback on explicit wrappers such as `pwsh -Command "Get-Item ."`. The canonical Codex hook name `Bash` covers several shells, so PSPilot skips invocations without a recognized PowerShell wrapper. The Skill and MCP tools are available while the hooks are untrusted. [Official Hook trust guide](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks)

## Verify a local build

After building, run the core tests, MCP and hook integration tests, and benchmarks from the project root.

```powershell
pwsh -NoProfile -File ./tests/unit/run.ps1
powershell.exe -NoProfile -File ./tests/unit/run.ps1
npm.cmd test
python ./tests/integration/skill_examples.py
pwsh -NoProfile -File ./benchmarks/validate.ps1 -Iterations 10
node ./benchmarks/stdio.mjs 20
```

See the [architecture](docs/architecture.md), [test and benchmark results](docs/evaluation.md), [known limits and roadmap](docs/roadmap.md), and [changelog](CHANGELOG.md).

## Contribute

Open a GitHub issue using the PowerShell case form for a reproducible failure, false positive, or missed diagnostic. English and Chinese reports are welcome. Report vulnerabilities privately. [Contribution guide](CONTRIBUTING.md) · [Security policy](SECURITY.md) · [Release procedure](docs/releasing.md)

PSPilot's source is MIT-licensed. The full plugin ZIP includes the licenses and notices for the dependencies it bundles in `plugins/pspilot/THIRD-PARTY-NOTICES.txt`. [License](LICENSE)

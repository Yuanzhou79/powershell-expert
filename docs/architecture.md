# Architecture decisions

## 1. Feasibility

Host inspection on 2026-11-30 verified Windows 11 Home Chinese x64 (build 26200), a PowerShell Core 7.6.9 terminal, Windows PowerShell Desktop 5.1.26100.9818, Git 2.55.0.windows.3, Python 3.11.9, Node 24.14.0, Codex CLI 0.167.0 and desktop-bundled CLI 0.171.0-alpha.13.2. Git Bash is installed separately from Windows' bash.exe launcher. WSL lists distributions. curl.exe, Java and Docker are discoverable. Console input and output showed GB2312 and UTF-8 respectively, and PowerShell's native-output preference was UTF-8.

The standalone package uses the Agent Skills format and routes by execution capabilities such as a one-shot process or a persistent session. Host-specific discovery paths and tool names live in separate guides. The portable Skill uses the host's own command runner. The optional Codex integration adds a local marketplace and a stdio MCP server. CLI discovery and the desktop GUI are separate verification surfaces.

The official shell hook matcher is Bash on every platform. The documented command payload does not identify the target shell. A hook's own PowerShell process provides no evidence about the invocation it observes. The diagnostic hooks therefore require an explicit, conservatively recognized PowerShell wrapper. Trust stays with Codex.

- [OpenAI plugin packaging](https://developers.openai.com/plugins/build/plugins)
- [Agent Skills format](https://agentskills.io/specification)
- [Codex skills](https://learn.chatgpt.com/docs/build-skills)
- [Codex MCP](https://learn.chatgpt.com/docs/extend/mcp)
- [Codex Hooks](https://learn.chatgpt.com/docs/hooks)
- [Instruction precedence and AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
- [MCP TypeScript SDK v2](https://ts.sdk.modelcontextprotocol.io/v2/)
- [PowerShell ParseInput](https://learn.microsoft.com/en-us/dotnet/api/system.management.automation.language.parser.parseinput)
- [PowerShell argument parsing](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_parsing)
- [PowerShell pipeline chains](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_pipeline_chain_operators)

## 2. Static analysis

A profile-free PowerShell 7 parser is authoritative for syntax on its own runtime. AST nodes and tokens feed deterministic advisory rules. Parsing on 7.x with a 5.1 target adds syntax compatibility findings. The core can also run under the real 5.1 parser. Results describe their parser, target, and runtime uncertainty. Rule IDs remain stable within a major version.

The validation payload provides a nullable parser verdict, the primary diagnostic, source and location, a list of bounded diagnostics, and an independent confirmation flag. Diagnostic types are AST errors, rule findings and runtime uncertainty. Locations are one-based. Suggested commands are nullable and require intent review.

## 3. Execution boundary

The MCP process starts a fixed script as a bounded worker. Requests are UTF-8 JSON on stdin. A warm worker handles one request at a time, with up to two workers per server. An idle worker exits after 30 seconds, and the server resets a worker on cancellation, timeout or invalid output. The worker inherits a small OS and PATH variable allowlist and starts without a profile. Source is passed as data and never evaluated. Native execution stays with Codex, where sandbox policy, confirmation, workdir, output and time limits apply. Diagnostics classify provided text and return fixed guidance without quoting tool output.

## 4. Packaging

The standalone ZIP ships the Skill, references, probes, and license. The full ZIP additionally ships the Codex local marketplace and a pre-bundled stdio server. npm installs only during development or build. The plugin lifecycle scripts use the official Codex CLI, preview by default, and require explicit application for configuration changes. Global instructions and PowerShell profiles are outside their scope.

# Codex

Install the standalone folder as `.agents/skills/powershell-expert/` at the repository root, or under `~/.agents/skills/` for user scope. Select `$powershell-expert` in a session in the repository. See [Codex Skill discovery](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills).

Use the execution tool's declared shell and workdir. A generic PowerShell selector may invoke `pwsh`. If the task requires Windows PowerShell 5.1, invoke `powershell.exe` explicitly and check the version in that process. In tool sets with `exec_command` and `write_stdin`, keep using the returned session ID only when the task depends on the still-running process.

## Optional PSPilot MCP tools

Use a tool below only if it is advertised in the current session. A standalone Skill installation is ready to use with shell execution alone.

| Question | Tool |
| --- | --- |
| Which shell can the observer see? | `detect_shell` reports the MCP worker's environment and any supplied target shell label. |
| How does a command resolve? | `resolve_command` reports worker-side resolution. Check the executing shell if its environment can differ. |
| Does the command parse or trigger a known rule? | `validate_powershell` takes a known `shell` and optional `target_version`. `valid: null` means skipped. Use the target engine's parser when exact syntax compatibility matters. |
| How might the command be repaired? | `suggest_powershell` offers changes. Check that targets, inputs, and scope are preserved. |
| What failure fits the evidence? | `diagnose_error` takes an error ID, exit status, or short redacted excerpt. Confirm its suggestion in the executing shell. |

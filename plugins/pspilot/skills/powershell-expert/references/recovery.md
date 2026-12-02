# Failure diagnosis

Prefer `FullyQualifiedErrorId` and exception type to wording that can vary with `$PSUICulture`. Capture the error record at the failing operation if you control the script. If the terminal only exposes text, use the shortest relevant excerpt and keep the diagnosis provisional. For a path problem, check the workdir and intended literal path. For a parameter error, check the exact command and its version. For a timeout or failed mutation, check partial effects and narrow the next attempt.

## A command is found but its module fails to load

Inspect module candidates in the failing terminal. If 5.1 picks up a PowerShell 7 module from the inherited `PSModulePath`, a stock cmdlet can fail before it executes. For a failure involving `Get-ExecutionPolicy` or `Set-ExecutionPolicy`, for example, start with these read-only checks.

```powershell
$PSVersionTable.PSVersion
$PSHOME
Get-Module -ListAvailable -Name Microsoft.PowerShell.Security |
    Select-Object Name, Version, Path
```

Inspect `$env:PSModulePath` there if candidate locations look wrong. A managed terminal's Profile and startup environment can alter module or command resolution. A clean `-NoProfile` session can serve as a comparison. If the module loads and the script itself is rejected by policy, check `Get-ExecutionPolicy -List` and the script's provenance or signature. Follow the project's supported launch and signing flow. Leave profile, execution policy, and inherited module paths under the user's existing configuration.

## Optional PSPilot MCP tools

The Skill and the native terminal are sufficient for the examples in these references. If the PSPilot MCP server is installed, choose the single call that answers the question.

| Question | Tool |
|---|---|
| What context is available to the observer? | `detect_shell` reports the MCP worker and can report a supplied target shell label. Its PATH, workdir, and profile-dependent state belong to the worker. |
| How does a command name resolve? | `resolve_command` reports worker-side resolution. Use `Get-Command -All` in the target terminal when its environment can differ. |
| Does the candidate parse or match known rules? | `validate_powershell` accepts a known `shell` and optional `target_version`. `valid: null` means skipped. The worker uses its own parser with target-version rules. For exact compatibility use the target engine's parser. Use `diagnostics` for findings and the native approval flow for changes. |
| Is there a repair suggestion? | `suggest_powershell` gives advice. Verify that it preserves the intended targets, inputs, and scope. |
| What kind of failure was observed? | `diagnose_error` accepts a short error ID, exit status, or excerpt. Confirm the suspected cause using evidence from the target terminal. |

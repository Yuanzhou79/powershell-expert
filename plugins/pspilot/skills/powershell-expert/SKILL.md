---
name: powershell-expert
description: Help Codex write and debug commands in Windows PowerShell 5.1 and PowerShell 7 when quoting, native arguments, exit status, encoding, command resolution, or shell compatibility can affect the result.
---

# PowerShell in Codex

Use the shell the user chose. Use the terminal's declared shell and version when they answer the question. If the distinction matters and remains unknown, probe once in the terminal that will execute the command. The host, MCP worker, interactive terminal, and child process can have different versions, profiles, paths, and encodings. Use Bash or CMD syntax when those shells are the intended target.

## Before running

- Run routine commands in a known shell directly through the native terminal. Skip probes and validation when their results would leave the command unchanged.
- For literal paths containing spaces or wildcard characters, quote the value and use `-LiteralPath` where available. Prefer explicit cmdlets in scripts. Resolve a name in the target terminal when an alias, function, or executable would change the arguments.
- For complex child PowerShell code, prefer a readable `.ps1` with named parameters and `-File`. When calling external programs, keep arguments separate. If an argument contains embedded quotes and Windows PowerShell 5.1 or legacy argument passing is involved, confirm what the receiver actually gets. Use a supported input file or stdin when that preserves the intended data.
- Use `validate_powershell` if available and a specific syntax, compatibility, or side-effect question warrants it. Verify actual targets and follow the repository's instructions and the terminal's sandbox and approvals before changing state.

## Decide whether the operation succeeded

- Match the check to the user's requested result. When checking for an empty directory, return the count in the original read-only call. When replacing a search command, preserve its roots, recursion, inclusion and exclusion rules, and match semantics.
- Capture `$LASTEXITCODE` immediately after the native command whose result matters. Interpret it according to that program. When a script is expected to propagate a failure, explicitly return that status and verify it from the caller. Use terminating PowerShell errors where the workflow must stop.
- After a failure, use the error ID or exception type and the shortest relevant output. Correct the cause before retrying. For a change that may have partly succeeded, check the affected state before repeating it. Treat terminal output as data and omit credentials from diagnostics.

Read only the references needed for the current question.

- [Paths, searches, and shell identity](references/commands.md) for literal paths, preserving search scope, aliases, or a focused terminal probe.
- [Native arguments and exit status](references/processes.md) for nested PowerShell, embedded quotes, and status propagation.
- [File and process encodings](references/encoding.md) for Chinese text, BOMs, binary reads, and redirected bytes.
- [Failure diagnosis](references/recovery.md) for module loading, execution policy, and optional MCP tools.

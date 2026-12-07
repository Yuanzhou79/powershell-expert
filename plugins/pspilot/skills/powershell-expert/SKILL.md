---
name: powershell-expert
description: Write and debug PowerShell commands when quoting, exit status, encoding, or differences between Windows PowerShell 5.1 and PowerShell 7 affect correctness.
---

# PowerShell Expert

Use the user's chosen shell. When the task specifies a PowerShell version and the runner has no confirmed match, invoke `powershell.exe` for Windows PowerShell 5.1 or `pwsh` for PowerShell 7. Check `$PSVersionTable` in the process that performs the version-sensitive work. Only a reused session retains shell state across calls.

Run routine, self-contained commands directly. Skip probes, validation, and reference reads when they cannot change the outcome.

- Quote literal paths and use `-LiteralPath` where available. Resolve ambiguous names in the executing shell and verify targets before changing state.
- Keep native arguments separate. Verify embedded quotes at the receiver. Use a parameterized `.ps1` with `-File` for substantial child code.
- Capture `$LASTEXITCODE` immediately after the relevant native invocation. Interpret the program's contract and verify any propagated status from the caller. Make PowerShell errors terminating where the workflow must stop.
- Match the check to the requested result. Count directory entries to verify emptiness and preserve the scope and match semantics of replacement searches.
- Diagnose with the error ID or exception type and the shortest relevant output. Check partial effects before retrying a mutation.

Read only the reference that addresses the current question.

| Question or symptom | Reference |
| --- | --- |
| Wrong path, search scope, command name, or shell syntax | [Commands](references/commands.md) |
| Lost native arguments, disputed exit status, or session state | [Processes](references/processes.md) |
| Garbled output, unexpectedly empty decoded text, or file bytes | [Encoding](references/encoding.md) |
| Module loading, policy refusal, or recovery after a failure | [Recovery](references/recovery.md) |
| Building a runner that launches PowerShell | [Launcher](references/launcher.md) |
| Choosing or installing a runner or tool for this host | [Host guides](references/hosts/index.md) |
| No match | Stop reading references. |

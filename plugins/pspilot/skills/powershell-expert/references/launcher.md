# Launching PowerShell from a tool

Apply these settings only to child processes your launcher owns. Preserve user and machine environment variables, PowerShell profiles, and execution policy. Use `-NoProfile` when the execution contract calls for an isolated startup.

## Windows PowerShell 5.1 loads a PowerShell 7 module

A launcher can pass the parent's `PSModulePath` to `powershell.exe`. A Core-only module can then win command resolution, so a stock cmdlet such as `Get-ExecutionPolicy` may fail during autoload.

Remove `PSModulePath` from the **child environment map** before starting 5.1 so the target engine can build its own defaults. Verify `$PSHOME`, the effective module path, and the module candidate paths in the child. If you require a deterministic path, supply a child-only allowlist using the target's architecture and installation, including the built-in modules under its `$PSHOME\Modules`. Add compatible application dependencies explicitly. Omitting the inherited path can also omit intentional custom module locations.

## Redirected text is corrupted or incomplete

Use an explicit encoding agreement for output you control, such as UTF-8 set before any PowerShell console writes. Otherwise probe with known non-ASCII text under the real launch configuration. Cache the **encoding label**, keyed by the resolved executable and version, startup flags or profile, redirection or PTY mode, and encoding-relevant environment. A native writer may choose its own encoding, so include the writer when it differs.

Drain stdout and stderr concurrently with a separate incremental decoder for each stream, then flush both decoders at EOF. Re-probe after a configuration change or a decoding failure and allow a per-run override. A child can change `[Console]::OutputEncoding` mid-stream. A new label cannot reliably reconstruct mixed or already-decoded bytes. Use a fixed encoding, capture raw bytes where useful, and surface decoding failures.

## A one-shot call waits for input

Start one-shot calls with `-NonInteractive` and close stdin immediately when there is no input payload. For an explicit input protocol, write the payload and close stdin so the reader sees EOF. Native programs may wait even when PowerShell prompts are disabled, so enforce a timeout and report partial output separately from completion. Use a persistent interactive session when a command genuinely needs prompts. If the runner owns a PTY, prefer a completion signal over inferring success from the visible prompt.

## A wrapper loses the exit code

Return the actual child process status. Keep launch failure and timeout distinguishable from a completed invocation. When a dedicated script wrapper must forward a native program's exact status, resolve the intended executable first and capture its status immediately after it runs.

```powershell
& $program @arguments
$code = $LASTEXITCODE
exit $code
```

Verify propagation from the outer caller with a fixture that exits `23`. If the launcher changes to a `-Command` wrapper, repeat the same check. See [Processes](processes.md) for the two entry points.

See [PowerShell module path](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath) and [pwsh options and exit behavior](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pwsh).

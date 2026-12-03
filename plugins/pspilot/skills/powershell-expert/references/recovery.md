# Failure diagnosis

Use `FullyQualifiedErrorId` and the exception type when available. Capture the error record in the failing process. If the runner only exposes text, use the shortest relevant excerpt and keep the diagnosis provisional. Omit credentials from diagnostics. For a parameter error, check the resolved command and its version. For a syntax compatibility question, use the target PowerShell engine's parser. After a timeout or failed write, inspect partial effects before retrying.

## A command is found but its module fails to load

Inspect module candidates in the failing shell. If 5.1 picks up a PowerShell 7 module from the inherited `PSModulePath`, a stock cmdlet can fail before it executes. For a failure involving `Get-ExecutionPolicy` or `Set-ExecutionPolicy`, start with these read-only checks.

```powershell
$PSVersionTable.PSVersion
$PSHOME
Get-Module -ListAvailable -Name Microsoft.PowerShell.Security |
    Select-Object Name, Version, Path
```

Inspect `$env:PSModulePath` there if candidate locations look wrong. Use a separate `-NoProfile` run as a comparison when profiles might affect resolution. If the module loads and the script itself is rejected, check `Get-ExecutionPolicy -List` and the script's provenance or signature. Follow the project's launch and signing flow and preserve user configuration. For a child process your runner owns, see [Launcher](launcher.md).

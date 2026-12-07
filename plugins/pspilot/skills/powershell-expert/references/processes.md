# Native arguments and exit status

## Choose by session lifetime

| Capability | What to rely on |
| --- | --- |
| One-shot process | Each call starts fresh. Run the native command and capture its status in the same call. Check whether stdin is supported before using it. |
| Persistent session | Variables and location may survive within the same session. Prompts, wrappers, and later commands can change status. Capture it inside the block that produces it. |
| Script run | A separate `.ps1` child has its own working directory, startup settings, and process result. Verify the runner reports that child's exit code. |

## Pin the executing engine when it matters

Use `powershell.exe` for a Windows PowerShell 5.1 task and put this guard before version-sensitive work. For PowerShell 7 use `pwsh` and check the required version there.

```powershell
$version = $PSVersionTable.PSVersion
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $version.Major -ne 5 -or $version.Minor -ne 1) {
    throw "Windows PowerShell 5.1 required. Found $($PSVersionTable.PSEdition) $version."
}
```

Launch the child using the current shell's syntax. If the required engine is unavailable, report it before running the task.

## Preserve arguments across processes

PowerShell parses its command line first. Splat an argument array with `& $program @arguments` to express one array entry per intended argument. The receiver and forwarding mode determine what arrives. Windows PowerShell 5.1 and legacy forwarding can strip embedded quotes. PowerShell 7.3 made `$PSNativeCommandArgumentPassing` generally available. Its `Windows` mode still uses legacy forwarding for certain executables and file types, including `cmd.exe` and `.cmd` files.

- Keep a path with spaces in one argument. For a switch taking inline JSON or another value with embedded quotes, inspect what the receiver gets with a safe local test. A matching parent-shell echo and a zero exit code are insufficient evidence.
- Use an input file or stdin when the receiver supports it and the encoding is agreed. Pass the literal filename as one argument. For example, if a child script takes an `InputPath` parameter, use `& $pwshExe -NoProfile -File $scriptPath -InputPath $inputPath` and let the child read the file with the intended encoding. Preserve profile behavior when the task relies on it.
- For multiline child PowerShell code, put the code in a `.ps1` and pass its arguments separately. A `-Command` string adds a second layer of PowerShell parsing. `-EncodedCommand` can transport a trusted command as UTF-16LE Base64 when a string entry point is required. Its execution and exit-status semantics are still those of a command.

If a Windows PowerShell 5.1 CLI accepts only an inline argument, test the receiver. For Python in the benchmark fixture, this fixed command line delivers one exact JSON argument.

```powershell
python.exe --% receive.py "{\"label\":\"Release 5.1\",\"enabled\":true}"
```

Keep this form for fixed input. The target executable parses the Windows command line, and PowerShell does not expand its variables after `--%`.

## Capture status at each boundary

In the shell that invoked the external program, capture `$LASTEXITCODE` before another native call. If the command defines a nonzero success state such as a search with no matches, interpret it before deciding to stop. If a script owns the process result and must propagate a native command's failure, let it return that status explicitly.

```powershell
& $program @arguments
$code = $LASTEXITCODE
if ($code -ne 0) {
    exit $code
}
```

Use this pattern in a script that owns its exit contract. The program and arguments must already resolve in that session. A cmdlet needs its own error handling, such as `-ErrorAction Stop` for a nonterminating error that must abort the workflow. `$LASTEXITCODE` can retain an earlier native result after a cmdlet.

- `pwsh -File script.ps1` returns the script's explicit `exit N`. A normally completed script can return `0` even if its last native command returned a nonzero status.
- Invoking a script inside `-Command` can turn an explicit script exit into `1` or `0`, depending on the surrounding expression and subsequent commands. If a wrapper is necessary and its contract is to forward the called script's explicit exit, capture the called script's status immediately and explicitly return it from the wrapper. Test the wrapper through the same parent call with a known nonzero exit such as `23`.

See [PowerShell parsing](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing) and [pwsh exit behavior](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pwsh).

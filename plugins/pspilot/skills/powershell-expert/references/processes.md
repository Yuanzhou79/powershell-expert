# Native arguments and exit status

## Preserve arguments across processes

PowerShell parses its command line first. Native argument forwarding and the receiving executable determine what arrives. Splatting an argument array makes the intended boundaries readable. Windows PowerShell 5.1 and legacy argument passing can still strip embedded quotation marks. PowerShell 7.3 and newer expose `$PSNativeCommandArgumentPassing`. In `Windows` mode, some Windows executables and script types still use legacy handling.

- Keep a path with spaces in one argument. For a switch taking inline JSON or another value with embedded quotes, inspect what the receiver gets with a safe local test. A matching parent-shell echo and a zero exit code are insufficient evidence.
- Use an input file or stdin when the receiver supports it and the encoding is agreed. Pass the literal filename as one argument. For example, if a child script takes an `InputPath` parameter, use `& $pwshExe -NoProfile -File $scriptPath -InputPath $inputPath` and let the child read the file with the intended encoding. Preserve profile behavior when the task relies on it.
- For multiline child PowerShell code, put the code in a `.ps1` and pass its arguments separately. A `-Command` string adds a second layer of PowerShell parsing. `-EncodedCommand` can transport a trusted command as UTF-16LE Base64 when a string entry point is required. Its execution and exit-status semantics are still those of a command.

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

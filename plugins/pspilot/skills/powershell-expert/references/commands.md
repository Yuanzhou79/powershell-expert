# Paths, searches, and shell identity

- Quote literal values and use `-LiteralPath` on cmdlets such as `Get-Content` and `Select-String`. In Windows PowerShell 5.1, `>` can expand brackets even in a quoted filename. Use `Out-File -LiteralPath` with the intended encoding.
- Use `Get-Command -Name curl -All` in the executing shell if command precedence matters. An alias can take precedence over an executable. Use `curl.exe` when you need its native flags and it exists.
- To verify that a directory is empty, return `@(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop).Count` in the read-only call. A missing or unreadable directory is an error.
- In expandable strings, use `"${name}: $value"` so the colon cannot be parsed as part of the variable reference. Use a single-quoted here-string for literal multiline text.
- Windows PowerShell 5.1 needs explicit conditionals in place of `&&`, `||`, `??`, and the ternary operator. PowerShell 7.0 supports all four.

## Preserve search scope

Match the requested roots, depth, file types, exclusions, hidden and ignored files, binary policy, case sensitivity, and literal or regex matching. For example, to search hidden and ignored text files while excluding directories named `node_modules` at any depth, run this from the intended root.

```powershell
& rg --hidden --no-ignore -g '!node_modules/' -n -- 'test/helpers' .
$status = $LASTEXITCODE
```

After confirming `rg` ran, interpret `0` as matches, `1` as no matches, and `2` as an error. A narrower file-type filter can miss references.

## Identify the executing shell

- PowerShell. Inspect `$PSVersionTable.PSVersion`, `$PSVersionTable.PSEdition`, and `(Get-Process -Id $PID).Path`. Add `(Get-Location).Path` if the workdir matters.
- Bash. Source [probe-bash.sh](../scripts/probe-bash.sh) by its quoted path in the target shell. Git Bash and WSL can interpret Windows paths differently.
- CMD. Run [probe-cmd.cmd](../scripts/probe-cmd.cmd) in the target shell. CMD expands percent variables and has its own quoting rules.

# PowerShell command patterns

| Task | PowerShell pattern |
|---|---|
| Read a known UTF-8 file literally | `Get-Content -LiteralPath 'D:\研究 数据\a[1].txt' -Raw -Encoding UTF8` |
| Write text to a literal output path | `$text \| Out-File -LiteralPath $outputPath -Encoding UTF8` |
| Compose paths | `$path = Join-Path $workspace '研究 数据\a.txt'` |
| Pass arguments to a native executable | `$argsForGit = @('-C', $workspace, 'status', '--short'); & git.exe @argsForGit` |
| Run a specific executable path | `& 'C:\Program Files\Example\app.exe' '--version'` |
| Name existence and precedence | `Get-Command -Name curl -All` |
| Match text | `Select-String -LiteralPath $path -Pattern 'version\s*=' ` |
| Filter objects | `Get-ChildItem -LiteralPath $workspace -File \| Where-Object Length -gt 1024` |
| Verify an existing directory is empty | `@(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop).Count` |
| Expand before a colon | `"${name}: $value"` |
| Check a secret's presence | `[bool]$env:EXAMPLE_API_KEY` |

- Single quotes preserve literal text. Double a single quote inside a single-quoted string. PowerShell uses the backtick for double-quoted escapes. The backslash is a path separator or literal character in a PowerShell string. A native executable may apply its own argument parsing.
- A here-string opens with `@'` or `@"` followed by a newline. Close it with `'@` or `"@` at the start of a line. Use a literal here-string for JSON, regex examples or code to keep dollar signs intact.
- PowerShell `$(...)` is a subexpression and can produce objects. In Bash, `$(...)` substitutes standard output as text. Check the enclosing shell and expected output type before changing it.
- For PowerShell text output to a filename containing wildcard characters, use `Out-File -LiteralPath` and the required encoding. In Windows PowerShell 5.1, `>` can expand brackets in a filename even when the path is quoted.
- Windows PowerShell 5.1 needs explicit conditionals in place of `&&`, `||`, null coalescing, and ternary syntax. When targeting PowerShell 7, check the specific version before using features introduced in later minor releases.

## Preserve search scope

Keep the search root, traversal depth, included file types, excluded directories, ignored or hidden files, case handling, and literal or regex matching as the task requires. Check which files the replacement can see before treating an empty result as an answer. For example, `git grep` without additional options searches tracked working-tree paths. `rg` normally skips ignored and hidden paths and has its own binary handling. An ordinary project search can use the repository's existing search tool and defaults.

For a recursive text search that includes hidden and ignored files but excludes every `node_modules` directory, use an available `rg` in the intended workspace.

```powershell
& rg --hidden --no-ignore -g '!node_modules/' -n -- 'test/helpers' .
$status = $LASTEXITCODE
```

For `rg`, `0` means matches, `1` means none, and `2` indicates an error. Apply these meanings only after confirming that `rg` ran. A replacement that searches only `*.mjs` can miss references in other file types. Keep the broader scan when the task asks for all text references.

## Probe the target terminal itself

- PowerShell. Use `$PSVersionTable.PSVersion; $PSVersionTable.PSEdition; (Get-Process -Id $PID).Path` for identity. Add `(Get-Location).Path` if the workdir matters. Use `Get-Command -Name $name -All | Select-Object Name,CommandType,Source,Definition` for one ambiguous name. For example, `curl` can resolve to an alias or an external program. Use `curl.exe` when that executable is available and its CLI behavior is intended.
- Bash. Run `printf '%s\n' "$BASH_VERSION" "$PWD" "${MSYSTEM-}" "${WSL_DISTRO_NAME-}"; uname -sr; locale charmap; command -v git curl grep` in the target Bash. MSYS paths and WSL Linux paths have different mappings and argument rules.
- CMD. In the target CMD use `ver`, `cd`, `chcp` and `where.exe git.exe`. CMD expands percent variables and uses different quoting rules.

For a focused built-in inventory, source [probe-bash.sh](../scripts/probe-bash.sh) with a quoted path in the target Bash. Run [probe-cmd.cmd](../scripts/probe-cmd.cmd) from the target CMD. These probes report environment presence and command kinds.

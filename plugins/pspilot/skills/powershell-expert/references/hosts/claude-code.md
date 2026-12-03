# Claude Code

Install the full folder as `.claude/skills/powershell-expert/` at the repository root, or under `~/.claude/skills/` for user scope. Use `/powershell-expert` in the project session. See [Claude Code Skills](https://code.claude.com/docs/en/skills).

Use the shell exposed in the current session. If the command starts in Bash, keep the outer invocation in Bash syntax and pass arguments separately to `pwsh.exe -File` for PowerShell 7 or `powershell.exe -File` for Windows PowerShell 5.1. Check how the invoking shell maps paths and capture the child status in the same call. Verify the child's edition and working directory if either affects the result.

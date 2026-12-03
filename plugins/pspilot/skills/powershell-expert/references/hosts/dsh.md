# DeepSeek Harness

Install the full folder under `.agents/skills/` for shared project discovery, under `.dsh/skills/` for a DeepSeek Harness project override, or under `<dshHome>/skills/` for user scope. Confirm that the Skill catalog shows `powershell-expert`. See [Harness Skill discovery and precedence](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/skills.md).

The following tools were observed in a Windows Desktop profile. Check the tools advertised by your current profile before selecting one.

| Capability | Tool and behavior |
| --- | --- |
| One-shot process | `pwsh` started a fresh PowerShell 7 process per call. Capture status in that call and use inputs that need no interactive stdin. |
| Persistent session | With the optional Harness PSPilot bundle, `pspilot_pty_exec` ran commands in a reusable Windows PowerShell 5.1 PTY. A timeout can return partial output. Use `pspilot_pty_read` for the screen and `pspilot_pty_send` for interactive input when needed. |
| Script run | With the same bundle, `pspilot_run` starts a separate `.ps1` process. Use the returned task ID in `pspilot_read` for streams and the child's exit result. |

With the Skill alone, use the profile's available command runner. Probe the actual task process when version or encoding matters.

# GitHub Copilot

Place the complete `powershell-expert/` directory in `.github/skills/` in the repository, or in `~/.copilot/skills/` for personal use. In VS Code, look for it in Agent Customizations and name it when a PowerShell task needs it. Other Copilot surfaces can discover additional roots. [Copilot Agent Skills](https://docs.github.com/en/copilot/concepts/customizations/agent-skills) · [VS Code skill locations](https://code.visualstudio.com/docs/agents/reference/agent-skills-reference#skill-locations)

Choose an execution runner that has the required PowerShell version. On a remote workspace, the shell and filesystem can differ from your Windows editor. Probe in the executing session only when that distinction changes the command. A runner without PowerShell can use the references to reason about an issue and state which behavior still needs a real PowerShell check.

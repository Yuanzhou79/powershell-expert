[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param([switch]$Apply, [string]$Codex = 'codex')
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$market = 'pspilot-local'
$plugin = 'pspilot@pspilot-local'
Write-Host 'Codex will remove the PSPilot registration, its managed cache, and the dedicated marketplace registration.'
Write-Host 'Commands to run:'
Write-Host "  codex plugin remove $plugin"
Write-Host "  codex plugin marketplace remove $market"
Write-Host 'Rollback: rerun scripts/install.ps1 from the desired release folder.'
if (-not $Apply) { return }
$null = Get-Command -Name $Codex -ErrorAction Stop
if ($PSCmdlet.ShouldProcess($plugin, 'Uninstall the plugin and remove its dedicated marketplace registration')) {
    & $Codex plugin remove $plugin
    if ($LASTEXITCODE -ne 0) { throw 'Codex could not remove the plugin. Inspect codex plugin list before proceeding.' }
    & $Codex plugin marketplace remove $market
    if ($LASTEXITCODE -ne 0) { throw 'Plugin removal succeeded. Inspect codex plugin marketplace list before retrying marketplace removal.' }
}

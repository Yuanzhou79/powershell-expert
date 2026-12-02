[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param([switch]$Apply, [switch]$ReplaceMarketplace, [string]$Codex = 'codex')
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
$market = 'pspilot-local'
$plugin = "pspilot@$market"
$bundle = Join-Path $root 'plugins/pspilot/mcp-server/server.bundle.mjs'

function Invoke-Codex {
    & $Codex @args
    if ($LASTEXITCODE -ne 0) { throw "Codex command failed: $($args -join ' ')" }
}

$null = Get-Command -Name $Codex -ErrorAction Stop
$inventory = (Invoke-Codex plugin marketplace list --json) -join [Environment]::NewLine | ConvertFrom-Json
$previous = @($inventory.marketplaces | Where-Object { $_.name -ceq $market })
if ($previous.Count -gt 1) { throw "More than one marketplace named $market is visible." }
$oldRoot = $previous.root
$replace = $oldRoot -and [IO.Path]::GetFullPath($oldRoot) -ne [IO.Path]::GetFullPath($root)

Write-Host 'This updates Codex user configuration and the managed PSPilot cache.'
if ($replace) {
    Write-Host "Current marketplace folder: $oldRoot"
    Write-Host "Replacement folder: $root"
    Write-Host "With -ReplaceMarketplace, run codex plugin marketplace remove $market first."
    Write-Host "Rollback: register '$oldRoot' again and reinstall $plugin. Keep both release folders."
} else {
    Write-Host 'Rollback: use scripts/uninstall.ps1 from this release.'
}
Write-Host "  codex plugin marketplace add '$root'"
Write-Host "  codex plugin add $plugin"
if (-not $Apply) { return }
if (-not (Test-Path -LiteralPath $bundle -PathType Leaf)) {
    throw 'The MCP bundle is missing. Extract the release or build the source first.'
}
if ($replace) {
    if (-not $ReplaceMarketplace) { throw 'Review both marketplace paths and pass -ReplaceMarketplace to switch release folders.' }
    $previousManifest = Join-Path $oldRoot '.agents/plugins/marketplace.json'
    $previousCatalog = Get-Content -LiteralPath $previousManifest -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($previousCatalog.name -cne $market -or @($previousCatalog.plugins).Count -ne 1 -or
        $previousCatalog.plugins[0].name -cne 'pspilot' -or
        $previousCatalog.plugins[0].source.source -cne 'local' -or
        $previousCatalog.plugins[0].source.path -cne './plugins/pspilot') {
        throw 'The previous source is not a dedicated PSPilot marketplace. Review it in Codex before changing it.'
    }
}

if (-not $PSCmdlet.ShouldProcess($plugin, "Register $root and install the plugin in Codex")) { return }
$removedPrevious = $false
$registeredReplacement = $false
try {
    if ($replace) {
        Invoke-Codex plugin marketplace remove $market
        $removedPrevious = $true
    }
    Invoke-Codex plugin marketplace add $root
    $registeredReplacement = $true
    Invoke-Codex plugin add $plugin
} catch {
    $failure = $_
    if ($removedPrevious) {
        try {
            if ($registeredReplacement) { Invoke-Codex plugin marketplace remove $market }
            Invoke-Codex plugin marketplace add $oldRoot
            Invoke-Codex plugin add $plugin
        } catch {
            Write-Warning "Automatic rollback did not complete. Inspect codex plugin marketplace list and restore '$oldRoot'."
        }
    }
    throw $failure
}

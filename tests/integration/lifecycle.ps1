$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$installer = Join-Path $project 'scripts/install.ps1'
$uninstaller = Join-Path $project 'scripts/uninstall.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('PSPilot lifecycle ' + [guid]::NewGuid().ToString('N'))
$oldRoot = Join-Path $fixture 'previous release'
$oldManifest = Join-Path $oldRoot '.agents/plugins/marketplace.json'
$null = New-Item -Path (Split-Path -Parent $oldManifest) -ItemType Directory -Force
Copy-Item -LiteralPath (Join-Path $project '.agents/plugins/marketplace.json') -Destination $oldManifest
$state = [pscustomobject]@{
    calls = [Collections.Generic.List[string]]::new()
    registered = $null
    failNextInstall = $false
}

$tracer = {
    $command = $args -join ' '
    $state.calls.Add($command)
    $global:LASTEXITCODE = 0
    if ($command -eq 'plugin marketplace list --json') {
        $marketplaces = @()
        if ($state.registered) { $marketplaces = @(@{ name = 'pspilot-local'; root = $state.registered }) }
        ConvertTo-Json -InputObject @{ marketplaces = $marketplaces } -Depth 4 -Compress
    } elseif ($command -eq 'plugin marketplace remove pspilot-local') {
        $state.registered = $null
    } elseif ($command -like 'plugin marketplace add *') {
        $state.registered = $args[3]
    } elseif ($command -eq 'plugin add pspilot@pspilot-local' -and $state.failNextInstall) {
        $state.failNextInstall = $false
        $global:LASTEXITCODE = 1
    } elseif ($command -notin 'plugin add pspilot@pspilot-local','plugin remove pspilot@pspilot-local') {
        throw "Unexpected mocked invocation: $command"
    }
}
Set-Item -LiteralPath Function:Invoke-TestCodex -Value $tracer.GetNewClosure()

function Assert-Calls([string[]]$Expected) {
    if (($state.calls -join '|') -cne ($Expected -join '|')) {
        throw "Unexpected Codex calls: $($state.calls -join ' | ')"
    }
    $state.calls.Clear()
}

$list = 'plugin marketplace list --json'
$remove = 'plugin marketplace remove pspilot-local'
$add = 'plugin add pspilot@pspilot-local'
$newSource = "plugin marketplace add $project"
$oldSource = "plugin marketplace add $oldRoot"

& $installer -Codex Invoke-TestCodex
Assert-Calls @($list)
& $installer -Codex Invoke-TestCodex -Apply -Confirm:$false
Assert-Calls @($list, $newSource, $add)

$state.registered = $oldRoot
try { & $installer -Codex Invoke-TestCodex -Apply -Confirm:$false; throw 'Replacement proceeded without explicit flag' }
catch { if ($_.Exception.Message -notmatch 'pass -ReplaceMarketplace') { throw } }
Assert-Calls @($list)

& $installer -Codex Invoke-TestCodex -Apply -ReplaceMarketplace -Confirm:$false
Assert-Calls @($list, $remove, $newSource, $add)
if ($state.registered -ne $project) { throw 'Replacement did not register the new source.' }

$state.registered = $oldRoot
$state.failNextInstall = $true
try { & $installer -Codex Invoke-TestCodex -Apply -ReplaceMarketplace -Confirm:$false; throw 'Mock failure was not handled' }
catch { if ($_.Exception.Message -notmatch 'Codex command failed') { throw } }
Assert-Calls @($list, $remove, $newSource, $add, $remove, $oldSource, $add)
if ($state.registered -ne $oldRoot) { throw 'Rollback did not restore the old source.' }

& $uninstaller -Codex Invoke-TestCodex
Assert-Calls @()
& $uninstaller -Codex Invoke-TestCodex -Apply -WhatIf
Assert-Calls @()
& $uninstaller -Codex Invoke-TestCodex -Apply -Confirm:$false
Assert-Calls @('plugin remove pspilot@pspilot-local', $remove)
Write-Host 'Lifecycle scenarios passed against the Codex CLI mock. All files retained.'

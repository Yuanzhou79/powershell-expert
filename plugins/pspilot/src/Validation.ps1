function Test-PSPilotCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Command,
        [ValidateSet('powershell', 'bash', 'git-bash', 'wsl-bash', 'cmd', 'unknown')][string]$Shell = 'powershell',
        [ValidatePattern('\A(?:5\.1|7\.\d{1,2})(?:\.\d{1,5})?\z')][string]$TargetVersion,
        [switch]$SkipDiscovery
    )
    if ($Command.Length -gt 32768) { throw 'Command exceeds 32768 UTF-16 code units.' }
    $parserVersion = $PSVersionTable.PSVersion
    $target = if ($TargetVersion) { [version]$TargetVersion } else { [version]$parserVersion.ToString().Split('-')[0] }
    $status = [ordered]@{
        valid = $null
        error_type = $null
        severity = 'none'
        rule_id = $null
        original_command = $Command
        line = $null
        column = $null
        explanation = 'PowerShell validation skipped because the target shell is different or unknown.'
        suggested_command = $null
        requires_confirmation = $false
        shell = $Shell
        parser_version = $parserVersion.ToString()
        target_version = $target.ToString()
        target_checked = $null
        runtime_verified = $false
        diagnostics = @()
        diagnostics_truncated = $false
    }
    if ($Shell -ne 'powershell') { return [pscustomobject]$status }

    # Symbol resolution and DSC can perform discovery while parsing.
    $guardText = $Command -replace ([string][char]96 + '\r?\n'), ''
    $guardText = $guardText.Replace([string][char]96, '')
    if ($guardText -match '(?is)\busing(?:\s+|<\#.*?\#>)+(?:module|assembly)\b|\bconfiguration\b(?=.*\{)|\bimport-dscresource\b') {
        $status.error_type = 'runtime'
        $status.severity = 'warning'
        $status.rule_id = 'PARSE_TIME_DISCOVERY_SKIPPED'
        $status.explanation = 'Possible module, assembly, or DSC discovery during parsing. Review these declarations separately.'
        $status.diagnostics = @([ordered]@{
            error_type = $status.error_type
            severity = $status.severity
            rule_id = $status.rule_id
            line = $null
            column = $null
            explanation = $status.explanation
            suggested_command = $null
            requires_confirmation = $false
        })
        return [pscustomobject]$status
    }

    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Command, [ref]$tokens, [ref]$parseErrors)
    $all = @(
        foreach ($item in $parseErrors) {
            New-PSPilotFinding $item.Extent ("AST_" + $item.ErrorId) $item.Message 'ast' 'error'
        }
        Get-PSPilotTokenFindings $tokens $ast $target
        Get-PSPilotAstFindings $ast $target (-not $SkipDiscovery)
    )
    $limit = 40
    $status.valid = @($parseErrors | Where-Object { $_ }).Count -eq 0
    $status.target_checked = if ($target.Major -eq $parserVersion.Major -and $target.Minor -eq $parserVersion.Minor) { 'native_parser' } else { 'heuristic' }
    $status.explanation = 'PowerShell parser accepted the input. Runtime behavior remains unverified.'
    $status.requires_confirmation = $true -in $all.requires_confirmation
    $status.diagnostics_truncated = $all.Count -gt $limit
    $order = @{ error = 0; high = 1; warning = 2; info = 3 }
    $status.diagnostics = @($all | Sort-Object { $order[$_.severity] }, { $_.line }, { $_.column } | Select-Object -First $limit)
    if ($status.diagnostics.Count) {
        foreach ($key in 'error_type', 'severity', 'rule_id', 'line', 'column', 'explanation', 'suggested_command') {
            $status[$key] = $status.diagnostics[0][$key]
        }
    }
    [pscustomobject]$status
}

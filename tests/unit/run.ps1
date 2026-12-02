$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../../plugins/pspilot/src/PSPilot.psm1') -Force
$fixtures = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'cases.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$failures = [Collections.Generic.List[string]]::new()
$passes = 0
foreach ($fixture in $fixtures) {
    if ($PSVersionTable.PSVersion.Major -lt 7 -and $fixture.command -match '\&\&|\|\||\?\?| \? |^1\.\.4 .+ -Parallel \{ \$_ \* 2 \}$') {
        continue
    }
    if ([Environment]::OSVersion.Platform -ne 'Win32NT' -and $fixture.rule -in 'BASH_NULL_REDIRECT','WINDOWS_FOREIGN_PATH') { continue }
    $options = @{ Command = $fixture.command; SkipDiscovery = $true }
    if ($fixture.target_version) { $options.TargetVersion = $fixture.target_version }
    if ($fixture.shell) { $options.Shell = $fixture.shell }
    try {
        $result = Test-PSPilotCommand @options
        $ids = @($result.diagnostics | ForEach-Object { $_.rule_id })
        if ($fixture.valid -ne $result.valid -or ($fixture.rule -and $fixture.rule -notin $ids) -or
            ($fixture.error_type -and $fixture.error_type -ne $result.error_type) -or
            ($null -ne $fixture.exact_rules -and ($ids -join ',') -ne ($fixture.exact_rules -join ',')) -or
            ($null -ne $fixture.requires_confirmation -and $fixture.requires_confirmation -ne $result.requires_confirmation) -or
            $result.runtime_verified -or $fixture.command -cne $result.original_command) {
            $failures.Add(('Unexpected result for {0} [valid={1}, wants {2}, rules={3}, wants {4}, confirm={5}]' -f $fixture.command, $result.valid, $fixture.valid, ($ids -join ','), $fixture.rule, $result.requires_confirmation))
        } else { $passes++ }
    } catch { $failures.Add(('Failed to analyze {0}: {1}' -f $fixture.command, $_.Exception.Message)) }
}

$diagnoses = @(
    @('ParserError', 'parser_error'),
    @('CommandNotFoundException', 'command_not_found'),
    @('ParameterBindingException', 'parameter_binding'),
    @('NamedParameterNotFound', 'parameter_binding'),
    @('ItemNotFoundException', 'path_not_found'),
    @('Cannot find path', 'path_not_found'),
    @('UnauthorizedAccessException', 'unauthorized'),
    @('sharing violation', 'file_in_use'),
    @('UnicodeDecodeError', 'encoding'),
    @('TimeoutException', 'timeout'),
    @('Unrelated output', 'unknown')
)
foreach ($pair in $diagnoses) {
    $result = Get-PSPilotDiagnosis -ErrorText $pair[0]
    if ($result.category -ne $pair[1] -or $result.auto_retry) { $failures.Add("Unexpected category for $($pair[0])") } else { $passes++ }
}
$nonzero = Get-PSPilotDiagnosis -ExitCode 7
$timeout = Get-PSPilotDiagnosis -TimedOut -ExitCode 7 -ErrorId ParserError
if ($nonzero.category -ne 'nonzero_exit' -or $timeout.category -ne 'timeout') {
    $failures.Add('Exit-code or timeout classification failed.')
} else { $passes += 2 }

if ($PSVersionTable.PSVersion.Major -lt 7) {
    $legacy = Test-PSPilotCommand 'Write-Output ok && Get-Item .'
    if ($legacy.valid -eq $false -and $legacy.target_checked -eq 'native_parser') { $passes++ }
    else { $failures.Add('Windows PowerShell should reject a 7.x pipeline chain.') }
}

if ($failures.Count) {
    $failures | ForEach-Object { Write-Host $_ }
    throw "$($failures.Count) failed, $passes passed."
}
Write-Host "$passes passed on PowerShell $($PSVersionTable.PSVersion) ($($fixtures.Count) validation fixtures)."

[CmdletBinding()]
param([ValidateRange(1, 100)][int]$Iterations = 10, [string]$OutputPath)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../plugins/pspilot/src/PSPilot.psm1') -Force
$all = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../tests/unit/cases.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$corpus = @($all | Where-Object { -not $_.shell -and ($_.rule -notin 'BASH_NULL_REDIRECT','WINDOWS_FOREIGN_PATH' -or $IsWindows) })
$samples = [Collections.Generic.List[double]]::new()
$validSamples = @($corpus | Where-Object { $null -ne $_.exact_rules -and $_.valid -eq $true })

function Invoke-Fixture($Fixture) {
    $parameters = @{ Command = $Fixture.command; SkipDiscovery = $true }
    if ($Fixture.target_version) { $parameters.TargetVersion = $Fixture.target_version }
    Test-PSPilotCommand @parameters
}

$falsePositives = @($validSamples | Where-Object { (Invoke-Fixture $_).diagnostics.Count -gt 0 })
$flaggedExpected = @($corpus | Where-Object { $_.rule })
$misses = @($flaggedExpected | Where-Object { $_.rule -notin (Invoke-Fixture $_).diagnostics.rule_id })
for ($pass = 0; $pass -lt $Iterations; $pass++) {
    foreach ($fixture in $corpus) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $null = Invoke-Fixture $fixture
        $watch.Stop()
        $samples.Add($watch.Elapsed.TotalMilliseconds)
    }
}
$sorted = @($samples | Sort-Object)
$report = [ordered]@{
    parser_version = $PSVersionTable.PSVersion.ToString()
    corpus_size = $corpus.Count
    timings = $sorted.Count
    mean_ms = [Math]::Round(($sorted | Measure-Object -Average).Average, 3)
    median_ms = [Math]::Round($sorted[[Math]::Ceiling($sorted.Count * 0.5) - 1], 3)
    p95_ms = [Math]::Round($sorted[[Math]::Ceiling($sorted.Count * 0.95) - 1], 3)
    maximum_ms = [Math]::Round($sorted[-1], 3)
    false_positive_cases = $falsePositives.Count
    expected_clean_cases = $validSamples.Count
    fixture_false_positive_rate = [Math]::Round($falsePositives.Count / $validSamples.Count, 4)
    missed_expected_rule_cases = $misses.Count
    expected_rule_cases = $flaggedExpected.Count
    scope = 'In-process warm static analysis with command discovery disabled. Fixture labels only.'
}
$json = ConvertTo-Json -InputObject $report
if ($OutputPath) { $json | Set-Content -LiteralPath $OutputPath -Encoding utf8 }
$json

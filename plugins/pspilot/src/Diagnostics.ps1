$script:Diagnosis = [ordered]@{
    timeout = @('Command timed out.', 'Inspect partial state and choose a bounded, narrower command. Retry only when side effects are known safe.')
    parser_error = @('PowerShell could not parse the script.', 'Check the reported line with validate_powershell. Verify shell, quoting, and delimiters.')
    command_not_found = @('The shell could not resolve a command.', 'Check Get-Command -All in the target shell and verify the executable or module and PATH.')
    parameter_binding = @('PowerShell could not bind a parameter.', 'Check parameter names, sets and value types with Get-Help in the target shell.')
    path_not_found = @('The requested path or provider item is missing.', 'Check the workdir and Test-Path -LiteralPath against the intended target.')
    file_in_use = @('A process is holding a file or directory in use.', 'Identify the owner and close or coordinate with it before retrying.')
    unauthorized = @('The operation was denied by a permission boundary.', 'Check the target permissions and use the established approval flow if required.')
    encoding = @('The output or file could not be decoded as expected.', 'Check the source encoding and choose an explicit decoder or -Encoding.')
    nonzero_exit = @('The command returned a nonzero exit status.', 'Read the command documentation for the captured exit code and inspect the relevant error output.')
    unknown = @('The available evidence does not identify a known class.', 'Capture the exact error ID, exit code and workdir before changing the command.')
}
$script:ErrorPatterns = [ordered]@{
    timeout = 'TimeoutException|\b(?:execution timeout|timed out)\b|\u8d85\u65f6'
    parser_error = 'ParserError|UnexpectedToken|IncompleteParseException|MissingEndCurlyBrace|TerminatorExpectedAtEndOfString|VariableReferenceWithDrive|\bsyntax error\b'
    command_not_found = 'CommandNotFoundException|is not recognized as the name of|command not found|\u65e0\u6cd5\u5c06.+\u8bc6\u522b\u4e3a'
    parameter_binding = 'ParameterBinding|NamedParameterNotFound|AmbiguousParameterSet|Cannot bind (?:argument|parameter)|parameter cannot be found|\u627e\u4e0d\u5230\u4e0e\u53c2\u6570\u540d\u79f0|\u65e0\u6cd5\u7ed1\u5b9a'
    path_not_found = 'ItemNotFoundException|PathNotFound|DirectoryNotFoundException|FileNotFoundException|Cannot find path|No such file or directory|\u627e\u4e0d\u5230\u8def\u5f84'
    file_in_use = 'SharingViolation|0x80070020|being used by another process|sharing violation|\u53e6\u4e00\u4e2a\u8fdb\u7a0b.*\u4f7f\u7528|\u6b63\u7531\u53e6\u4e00\u8fdb\u7a0b\u4f7f\u7528'
    unauthorized = 'UnauthorizedAccessException|PermissionDenied|Access (?:is )?denied|Permission denied|\u62d2\u7edd\u8bbf\u95ee'
    encoding = 'DecoderFallbackException|EncoderFallbackException|Unicode(?:Decode|Encode)Error|invalid byte sequence|\u975e\u6cd5\u5b57\u8282\u5e8f\u5217'
}

function Get-PSPilotDiagnosis {
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$ErrorText = '',
        [AllowEmptyString()][string]$ErrorId = '',
        [Nullable[int]]$ExitCode,
        [switch]$TimedOut
    )
    $boundedText = $ErrorText.Substring(0, [Math]::Min(16384, $ErrorText.Length))
    $boundedId = $ErrorId.Substring(0, [Math]::Min(256, $ErrorId.Length))
    $category = 'unknown'
    $evidence = 'none'
    if ($TimedOut) {
        $category = 'timeout'
        $evidence = 'reported_timeout'
    } else {
        foreach ($key in $script:ErrorPatterns.Keys) {
            if ($boundedId -match $script:ErrorPatterns[$key]) {
                $category = $key
                $evidence = 'reported_error_id'
                break
            }
        }
        if ($category -eq 'unknown') {
            foreach ($key in $script:ErrorPatterns.Keys) {
                if ($boundedText -match $script:ErrorPatterns[$key]) {
                    $category = $key
                    $evidence = 'text_heuristic'
                    break
                }
            }
        }
        if ($category -eq 'unknown' -and $null -ne $ExitCode -and $ExitCode -ne 0) {
            $category = 'nonzero_exit'
            $evidence = 'reported_exit_code'
        }
    }
    [pscustomobject]@{
        category = $category
        explanation = $script:Diagnosis[$category][0]
        recommendation = $script:Diagnosis[$category][1]
        evidence = $evidence
        exit_code = $ExitCode
        auto_retry = $false
    }
}

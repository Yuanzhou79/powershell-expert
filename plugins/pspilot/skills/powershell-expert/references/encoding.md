# File and process encodings

Identify where the text was interpreted or converted to bytes. Script source, text files, and redirected process output are separate boundaries. A version or encoding reported by a sibling terminal is evidence for that terminal.

| Boundary | What to check |
|---|---|
| `.ps1` source containing non-ASCII characters | Windows PowerShell 5.1 can interpret UTF-8 without a BOM as the active ANSI code page. Use UTF-8 with a BOM for source that must run in 5.1. |
| Reading a known UTF-8 text file | Use `Get-Content -LiteralPath $path -Raw -Encoding UTF8` in either edition. Test a known non-ASCII value when the content feeds a parser or data transformation. |
| Writing PowerShell text to a file | In 5.1, `>` and `Out-File` default to UTF-16LE with BOM, and `Set-Content -Encoding UTF8` writes a UTF-8 BOM. In 7, ordinary text output defaults to UTF-8 without BOM. PowerShell 7.4+ direct native stdout redirection preserves bytes. Check the receiving program's expected format. |
| Reading raw bytes | Use `Get-Content -AsByteStream -Raw` in PowerShell 7 or `Get-Content -Encoding Byte -Raw` in Windows PowerShell 5.1, with `-LiteralPath` in both. For a small file, `[IO.File]::ReadAllBytes($absolutePath)` also works in both. |
| Capturing child stdout or stderr | Check the writer's encoding under the actual launch and redirection conditions. For text emitted by PowerShell, inspect `[Console]::OutputEncoding.WebName` in that process. A launched executable can choose its own encoding. Decode incrementally, with separate state per captured stream. |
| Piping text into a native program | `$OutputEncoding` affects the text PowerShell sends to the native program. Set an explicit encoding where the consumer's input protocol calls for it and the process or script owns that boundary. |

For an intentional UTF-8-without-BOM text write on either edition, the same .NET call can express the required bytes.

```powershell
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText($absolutePath, $text, $utf8)
```

Use an absolute filesystem path with the .NET methods, and use `WriteAllText` when replacing or creating that exact file is intended. If the file already exists and must retain its encoding, determine the current format first.

For redirected output, probe only when the encoding affects a decision or when decoding failed. Run the probe with the same executable, redirection, and host conditions as the writer. A zh-CN child process reported CP936 in one hidden launch configuration. Other launch settings can yield UTF-8. If the child controls its own output, an explicit encoding agreement can remove the probe. Validate decoded text against a known non-ASCII value.

See [PowerShell character encoding](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding).

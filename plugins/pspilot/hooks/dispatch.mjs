import { runWorker } from '../mcp-server/worker.mjs';

export function getTarget(command) {
  // Restrict wrapper recognition to portable double quotes without expansion.
  // The canonical Bash tool name is shared by PowerShell, Bash, and CMD.
  const wrapper = /^\s*(pwsh|powershell)(?:\.exe)?(?:[ \t]+-(?:NoLogo|NoProfile|NonInteractive))*[ \t]+-Command[ \t]+"([^"$%!\u0060\\\u005e\r\n]+)"[ \t]*$/i.exec(command);
  if (!wrapper) return null;
  return {
    command: wrapper[2],
    target_version: wrapper[1].toLowerCase() === 'powershell' ? '5.1' : undefined,
  };
}

function failureFromResponse(response) {
  if (response && typeof response === 'object' && !Array.isArray(response)) {
    if (response.timed_out === true) return { timed_out: true };
    if (Number.isInteger(response.exit_code) && response.exit_code !== 0) {
      return { exit_code: response.exit_code, error_text: String(response.stderr ?? '').slice(0, 16384) };
    }
    return null;
  }
  if (typeof response !== 'string') return null;
  // Codex native shell's text envelope. Never read status from the child output.
  const header = /^(?:Chunk ID: [^\r\n]+\r?\n)?Wall time: [\d.]+ seconds\r?\nProcess exited with code (-?\d+)\r?\n(?:Original token count: \d+\r?\n)?(?:Final output|Output):\s*\r?\n/i.exec(response);
  if (!header || Number(header[1]) === 0) return null;
  return { exit_code: Number(header[1]), error_text: response.slice(header[0].length, header[0].length + 16384) };
}

export async function handleHook(event, worker = runWorker) {
  if (event?.tool_name !== 'Bash' || typeof event.tool_input?.command !== 'string') return null;
  const eventName = event.hook_event_name;
  const target = getTarget(event.tool_input.command);
  if (!target || target.command.length > 8192) return null;

  let detail;
  if (eventName === 'PreToolUse') {
    const result = await worker({ operation: 'validate_powershell', ...target, skip_discovery: true });
    const findings = result.diagnostics.filter((item) => item.severity !== 'info').slice(0, 3);
    if (!findings.length) return null;
    detail = findings.map((item) => {
      // Stable parser IDs only. Parser error text can quote submitted source.
      if (item.error_type === 'ast') return item.rule_id + ' at line ' + item.line + ', column ' + item.column + '.';
      return item.rule_id + ' — ' + item.explanation;
    }).join(' ');
  } else if (eventName === 'PostToolUse') {
    const evidence = failureFromResponse(event.tool_response);
    if (!evidence) return null;
    const result = await worker({ operation: 'diagnose_error', ...evidence });
    detail = result.explanation + ' ' + result.recommendation;
  } else {
    return null;
  }

  return { hookSpecificOutput: { hookEventName: eventName, additionalContext: 'PSPilot: ' + detail } };
}

export async function runHook(input = process.stdin, output = process.stdout) {
  try {
    const chunks = [];
    let length = 0;
    for await (const chunk of input) {
      length += chunk.length;
      if (length > 128 * 1024) return;
      chunks.push(chunk);
    }
    const event = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    const summary = await handleHook(event);
    if (summary) output.write(JSON.stringify(summary) + '\n');
  } catch {
    // Best-effort diagnostics. A failed check leaves the native call untouched.
  }
}

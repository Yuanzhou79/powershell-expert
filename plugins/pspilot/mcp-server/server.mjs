import { McpServer } from '@modelcontextprotocol/server';
import { serveStdio } from '@modelcontextprotocol/server/stdio';
import * as z from 'zod/v4';
import { createWorker } from './worker.mjs';

const shells = z.enum(['powershell', 'bash', 'git-bash', 'wsl-bash', 'cmd', 'unknown']);
const commandName = z.string().max(193).regex(/^(?:[A-Za-z0-9_.-]{1,96}\\)?[A-Za-z0-9_][A-Za-z0-9_.-]{0,95}$/);
const validation = z.strictObject({
  command: z.string().max(32768).describe('PowerShell source as data. Avoid submitting embedded secrets.'),
  shell: shells.optional().describe('Target shell. Defaults to powershell. Other shells skip PowerShell parsing.'),
  target_version: z.string().regex(/^(?:5\.1|7\.\d{1,2})(?:\.\d{1,5})?$/).optional(),
  skip_discovery: z.boolean().optional().describe('Avoid PATH and command-discovery checks.'),
});

const annotations = { readOnlyHint: true, destructiveHint: false, openWorldHint: false };

function result(data) {
  return {
    content: [{ type: 'text', text: JSON.stringify(data) }],
    structuredContent: data,
  };
}

function errorResult(message) {
  return { content: [{ type: 'text', text: message }], isError: true };
}

serveStdio(() => {
  const server = new McpServer({ name: 'pspilot', version: '2.1.0' }, { maxToolInputElements: 80 });
  const workers = [createWorker(), createWorker()];
  process.stdin.once('end', () => workers.forEach((worker) => worker.close()));

  function register(name, description, inputSchema, operation = name, transform = (data) => data) {
    server.registerTool(name, { description, inputSchema, annotations }, async (args, ctx) => {
      const worker = workers.find((candidate) => !candidate.busy);
      if (!worker) return errorResult('PSPilot is busy. Wait for the pending analyses to complete.');
      try {
        return result(transform(await worker.run({ ...args, operation }, ctx.signal)));
      } catch (error) {
        return errorResult(error.message);
      }
    });
  }

  register('detect_shell', 'Inspect the profile-free PowerShell observer, OS, encodings and selected commands. Use a shell-native probe for the target terminal and profile.', z.strictObject({
    shell: shells.optional().describe('Known target shell declared by the caller.'),
    include_paths: z.boolean().optional().describe('Include system and executable paths. Environment values outside the path allowlist are omitted.'),
    command_names: z.array(commandName).max(32).optional(),
  }));
  register('validate_powershell', 'Statically check PowerShell syntax and advisory rules. Valid means the parser accepted the text. Execute with the native Codex terminal.', validation);
  register('suggest_powershell', 'Return focused, static repair guidance for PowerShell. Suggestions may need review. No changes are applied.', validation, 'validate_powershell', (data) => ({
    valid: data.valid,
    requires_confirmation: data.requires_confirmation,
    suggestions: data.diagnostics.map(({ rule_id, line, column, explanation, suggested_command }) => ({
      rule_id, line, column, explanation, suggested_command,
    })),
  }));
  register('resolve_command', 'Inspect alias, cmdlet, function, script and executable resolution in the profile-free observer. Accepts names, including module-qualified names.', z.strictObject({
    name: commandName,
  }));
  register('diagnose_error', 'Classify a PowerShell failure from a known error ID, exit code or brief output excerpt. Returns fixed guidance without echoing the excerpt.', z.strictObject({
    error_text: z.string().max(16384).optional(),
    error_id: z.string().max(256).optional(),
    exit_code: z.number().int().min(-2147483648).max(2147483647).optional(),
    timed_out: z.boolean().optional(),
  }));
  return server;
});

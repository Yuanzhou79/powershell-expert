import { Client } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';
import { performance } from 'node:perf_hooks';
import { fileURLToPath } from 'node:url';

const count = Number(process.argv[2] ?? 15);
if (!Number.isInteger(count) || count < 1 || count > 100) throw new Error('Choose a sample count from 1 to 100.');
const server = fileURLToPath(new URL('../plugins/pspilot/mcp-server/server.bundle.mjs', import.meta.url));
const client = new Client({ name: 'pspilot-benchmark', version: '1.0.0' });

let begin = performance.now();
await client.connect(new StdioClientTransport({ command: process.execPath, args: [server] }));
const handshake = performance.now() - begin;
const samples = [];
try {
  for (let index = 0; index < count; index += 1) {
    const command = index % 2 ? 'Get-Content -LiteralPath "研究 数据.txt" -Raw' : 'git status && Get-Item .';
    begin = performance.now();
    const response = await client.callTool({ name: 'validate_powershell', arguments: { command } });
    samples.push(performance.now() - begin);
    if (response.isError || response.structuredContent.valid !== true) throw new Error('Validation request failed.');
  }
} finally {
  await client.close();
}
const [cold, ...warm] = samples;
warm.sort((a, b) => a - b);
const round = (value) => Number(value.toFixed(2));
console.log(JSON.stringify({
  scope: 'Local SDK stdio round trip. The first request starts a PowerShell worker and later requests reuse it.',
  samples: count, handshake_ms: round(handshake),
  cold_ms: round(cold),
  warm_median_ms: warm.length ? round(warm[Math.ceil(warm.length * 0.5) - 1]) : null,
  warm_p95_ms: warm.length ? round(warm[Math.ceil(warm.length * 0.95) - 1]) : null,
  warm_mean_ms: warm.length ? round(warm.reduce((sum, current) => sum + current, 0) / warm.length) : null,
}, null, 2));

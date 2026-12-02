import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';

test('installer previews, upgrades, rolls back and delegates uninstall to Codex', () => {
  const script = fileURLToPath(new URL('./lifecycle.ps1', import.meta.url));
  const processResult = spawnSync(process.platform === 'win32' ? 'pwsh.exe' : 'pwsh',
    ['-NoProfile', '-NonInteractive', '-File', script], {
      windowsHide: true, encoding: 'utf8', timeout: 15000,
    });
  assert.equal(processResult.status, 0, processResult.stderr || processResult.error?.message);
  assert.match(processResult.stdout, /Lifecycle scenarios passed/);
});

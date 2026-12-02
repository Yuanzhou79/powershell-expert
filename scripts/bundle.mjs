import { build } from 'esbuild';
import { copyFile, readdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const result = await build({
  absWorkingDir: root,
  entryPoints: ['plugins/pspilot/mcp-server/server.mjs'],
  outfile: 'plugins/pspilot/mcp-server/server.bundle.mjs',
  platform: 'node',
  format: 'esm',
  target: 'node20',
  bundle: true,
  metafile: true,
  legalComments: 'eof',
  banner: { js: "import { createRequire as createPSPilotRequire } from 'node:module'; const require = createPSPilotRequire(import.meta.url);" },
});
const packages = [...new Set(Object.keys(result.metafile.inputs)
  .map((name) => /^node_modules\/(@[^/]+\/[^/]+|[^/]+)/.exec(name)?.[1])
  .filter(Boolean))].sort();
const notices = ['Licenses of dependencies bundled with the PSPilot MCP server.'];
for (const name of packages) {
  const folder = join(root, 'node_modules', name);
  const metadata = JSON.parse(await readFile(join(folder, 'package.json'), 'utf8'));
  const licenses = (await readdir(folder)).filter((file) => /^(?:license|notice)(?:[.-].*)?$/i.test(file));
  if (!licenses.length) throw new Error('Missing license file for ' + name);
  const content = await Promise.all(licenses.map((file) => readFile(join(folder, file), 'utf8')));
  notices.push(name + ' ' + metadata.version + ' (' + metadata.license + ')\n' + content.join('\n'));
}
await writeFile(join(root, 'plugins/pspilot/THIRD-PARTY-NOTICES.txt'), notices.join('\n\n'));
await copyFile(join(root, 'LICENSE'), join(root, 'plugins/pspilot/LICENSE'));

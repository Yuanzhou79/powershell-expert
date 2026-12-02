import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const worker = fileURLToPath(new URL('./worker.ps1', import.meta.url));
const maxOutput = 512 * 1024;
const safeVariables = new Set([
  'path', 'pathext', 'systemroot', 'windir', 'comspec', 'temp', 'tmp',
  'userprofile', 'homedrive', 'homepath', 'home', 'localappdata', 'appdata',
  'programdata', 'programfiles', 'programfiles(x86)', 'os', 'lang', 'lc_all',
  'msystem', 'wsl_distro_name', 'wsl_interop',
]);

function workerEnvironment() {
  return Object.fromEntries(
    Object.entries(process.env).filter(([name]) => safeVariables.has(name.toLowerCase())),
  );
}

export function createWorker() {
  let child;
  let pending;
  let idle;

  function finish(error, value) {
    const request = pending;
    if (!request) return;
    pending = undefined;
    clearTimeout(request.timeout);
    request.signal?.removeEventListener('abort', request.cancel);
    if (error) request.reject(new Error(error));
    else request.resolve(value);
  }

  function stop(reason) {
    clearTimeout(idle);
    const current = child;
    child = undefined;
    // Clear the pointer first, since a late exit must never break a new worker.
    if (current) current.kill();
    finish(reason ?? 'PowerShell worker stopped.');
  }

  function start() {
    const current = spawn(process.platform === 'win32' ? 'pwsh.exe' : 'pwsh', [
      '-NoLogo', '-NoProfile', '-NonInteractive', '-File', worker,
    ], {
      windowsHide: true,
      shell: false,
      env: workerEnvironment(),
      stdio: ['pipe', 'pipe', 'ignore'],
    });
    child = current;
    current.stdout.on('data', (chunk) => {
      if (current !== child) return;
      if (!pending) {
        stop('Unexpected output from the PowerShell worker.');
        return;
      }
      pending.length += chunk.length;
      if (pending.length > maxOutput) {
        stop('PowerShell analysis exceeded its output limit.');
        return;
      }
      pending.chunks.push(chunk);
      const newline = chunk.indexOf(10);
      if (newline === -1) return;
      try {
        if (newline !== chunk.length - 1) throw new Error('Unexpected worker frame.');
        const value = JSON.parse(Buffer.concat(pending.chunks).toString('utf8'));
        idle = setTimeout(() => stop(), 30000);
        finish(null, value);
      } catch {
        stop('PowerShell returned an invalid analysis response.');
      }
    });
    // EPIPE can race with close if PowerShell cannot start or rejects its script.
    current.stdin.on('error', () => {});
    current.on('error', (error) => {
      if (current !== child) return;
      stop(error.code === 'ENOENT'
        ? 'PowerShell 7 (pwsh) could not be found on the MCP process PATH.'
        : 'Could not start the PowerShell parser.');
    });
    current.on('close', () => {
      if (current === child) stop('PowerShell worker failed. Check the installed files and script execution policy.');
    });
  }

  return {
    get busy() { return Boolean(pending); },
    close: () => stop(),
    run(request, signal) {
      if (pending) return Promise.reject(new Error('PowerShell worker is busy.'));
      if (signal?.aborted) return Promise.reject(new Error('Analysis was cancelled.'));
      clearTimeout(idle);
      if (!child) start();
      return new Promise((resolve, reject) => {
        const cancel = () => stop('Analysis was cancelled.');
        const timeout = setTimeout(() => stop('Timed out waiting for the PowerShell parser.'), 6000);
        pending = { resolve, reject, timeout, cancel, signal, chunks: [], length: 0 };
        signal?.addEventListener('abort', cancel, { once: true });
        child.stdin.write(JSON.stringify(request) + '\n');
      });
    },
  };
}

export async function runWorker(request) {
  const instance = createWorker();
  try {
    return await instance.run(request);
  } finally {
    instance.close();
  }
}

import { spawn, spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const projectRoot = resolve(fileURLToPath(new URL('..', import.meta.url)));
const dashboardDir = resolve(projectRoot, 'Dashboard');
const npm = process.platform === 'win32' ? 'npm.cmd' : 'npm';

if (!existsSync(resolve(dashboardDir, 'node_modules'))) {
  console.log('[VELORA] Installing Dashboard dependencies for first run...');
  const install = spawnSync(npm, ['install'], { cwd: dashboardDir, stdio: 'inherit', shell: process.platform === 'win32' });
  if (install.status !== 0) process.exit(install.status ?? 1);
}

console.log('[VELORA] Starting the local API and workspace server...');
const server = spawn(npm, ['run', 'dev'], { cwd: dashboardDir, stdio: 'inherit', shell: process.platform === 'win32' });
server.on('exit', (code) => process.exit(code ?? 0));
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => server.kill(signal));
}

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const required = ['index.html','Store/index.html','Dashboard/index.html','Dashboard/overview.html','Dashboard/sales.html','Dashboard/inventory.html','Dashboard/alerts.html','vercel.json'];
for (const file of required) { try { if (!statSync(file).isFile()) throw new Error(); } catch { console.error(`Missing required deployment file: ${file}`); process.exitCode = 1; } }
const config = JSON.parse(readFileSync('vercel.json','utf8'));
if (!Array.isArray(config.rewrites)) throw new Error('vercel.json rewrites are invalid');
if (!process.exitCode) console.log('VELORA static frontend is ready for Vercel deployment.');

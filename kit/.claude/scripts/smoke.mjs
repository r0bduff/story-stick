// smoke.mjs - load UAT pages at desktop and mobile size, record errors, save screenshots.
// Usage: node .claude/scripts/smoke.mjs <baseUrl> <outDir> <path> [<path> ...]
// Behind Cloudflare Access, set CF_ACCESS_CLIENT_ID and CF_ACCESS_CLIENT_SECRET (a service token).
// Needs Playwright once per machine: npm i -D playwright && npx playwright install chromium
// Prints one JSON summary. Exit code 0 = every page loaded with no errors, 1 = something failed.
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

const [, , baseUrl, outDir, ...paths] = process.argv;
if (!baseUrl || !outDir || paths.length === 0) {
  console.error('usage: node smoke.mjs <baseUrl> <outDir> <path> [<path> ...]');
  process.exit(2);
}
mkdirSync(outDir, { recursive: true });

const headers = {};
if (process.env.CF_ACCESS_CLIENT_ID && process.env.CF_ACCESS_CLIENT_SECRET) {
  headers['CF-Access-Client-Id'] = process.env.CF_ACCESS_CLIENT_ID;
  headers['CF-Access-Client-Secret'] = process.env.CF_ACCESS_CLIENT_SECRET;
}

const viewports = {
  desktop: { width: 1440, height: 900 },
  mobile: { width: 390, height: 844 },
};

const browser = await chromium.launch();
const results = [];
for (const [label, viewport] of Object.entries(viewports)) {
  const context = await browser.newContext({ viewport, extraHTTPHeaders: headers });
  for (const path of paths) {
    const page = await context.newPage();
    const errors = [];
    page.on('console', (msg) => { if (msg.type() === 'error') errors.push(msg.text()); });
    page.on('pageerror', (err) => errors.push(String(err)));
    const url = new URL(path, baseUrl).toString();
    let status = null;
    try {
      const response = await page.goto(url, { waitUntil: 'networkidle', timeout: 30000 });
      status = response ? response.status() : null;
    } catch (err) {
      errors.push(`navigation failed: ${err.message}`);
    }
    const shot = join(outDir, `${label}${path.replace(/[^a-z0-9]+/gi, '_') || '_root'}.png`);
    await page.screenshot({ path: shot, fullPage: true }).catch(() => {});
    results.push({ viewport: label, url, status, errors, screenshot: shot,
      pass: status !== null && status < 400 && errors.length === 0 });
    await page.close();
  }
  await context.close();
}
await browser.close();

const pass = results.every((r) => r.pass);
console.log(JSON.stringify({ pass, results }, null, 2));
process.exit(pass ? 0 : 1);

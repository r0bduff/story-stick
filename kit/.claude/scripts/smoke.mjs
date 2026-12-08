// smoke.mjs - load UAT pages at desktop and mobile size, record errors, save screenshots.
// Usage: node .claude/scripts/smoke.mjs <baseUrl> <outDir> <path> [<path> ...]
// Behind Cloudflare Access: C1X_UAT_CF_ACCESS_CLIENT_ID and C1X_UAT_CF_ACCESS_CLIENT_SECRET (a service
// token; see C1X docs/qa/README.md). Never printed. CF_ACCESS_CLIENT_ID/SECRET still work as fallbacks.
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
const cfId = process.env.C1X_UAT_CF_ACCESS_CLIENT_ID || process.env.CF_ACCESS_CLIENT_ID;
const cfSecret = process.env.C1X_UAT_CF_ACCESS_CLIENT_SECRET || process.env.CF_ACCESS_CLIENT_SECRET;
if (cfId && cfSecret) {
  headers['CF-Access-Client-Id'] = cfId;
  headers['CF-Access-Client-Secret'] = cfSecret;
}

// C1X README "Phones first": phone 375×812 with touch, desktop 1280×800.
const viewports = {
  phone: { viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true },
  desktop: { viewport: { width: 1280, height: 800 } },
};

const browser = await chromium.launch();
const results = [];
for (const [label, options] of Object.entries(viewports)) {
  const context = await browser.newContext({ ...options, extraHTTPHeaders: headers });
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

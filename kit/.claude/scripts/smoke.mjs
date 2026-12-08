// smoke.mjs - load UAT pages at desktop and mobile size, record errors, save screenshots.
// Usage: node .claude/scripts/smoke.mjs <baseUrl> <outDir> <path> [<path> ...]
// Paths are relative to the site: "." is the home page, "tote-wall" is /tote-wall. Leave off the leading
// slash: Git Bash on Windows rewrites an argument like "/tote-wall" into "C:/Program Files/Git/tote-wall".
// Behind Cloudflare Access: C1X_UAT_CF_ACCESS_CLIENT_ID and C1X_UAT_CF_ACCESS_CLIENT_SECRET (a service
// token; see C1X docs/qa/README.md). Never printed. CF_ACCESS_CLIENT_ID/SECRET still work as fallbacks.
// Needs Playwright once per machine: npm i -D playwright && npx playwright install chromium
// Prints one JSON summary. Exit code 0 = every page loaded with no errors, 1 = something failed.
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

const [, , baseUrl, outDir, ...args] = process.argv;
if (!baseUrl || !outDir || args.length === 0) {
  console.error('usage: node smoke.mjs <baseUrl> <outDir> <path> [<path> ...]   (e.g. . tote-wall)');
  process.exit(2);
}
// "." or "" → "/", "tote-wall" → "/tote-wall". A drive-letter path means Git Bash rewrote "/x" on the way in.
const paths = args.map((p) => {
  if (/^[A-Za-z]:[\\/]/.test(p)) {
    console.error(`smoke.mjs: "${p}" looks like a path Git Bash rewrote. Pass site paths without the leading slash ("." for home, "tote-wall").`);
    process.exit(2);
  }
  return p === '.' || p === '' ? '/' : p.startsWith('/') ? p : `/${p}`;
});
mkdirSync(outDir, { recursive: true });

const site = new URL(baseUrl).origin;
const headers = {};
const cfId = process.env.C1X_UAT_CF_ACCESS_CLIENT_ID || process.env.CF_ACCESS_CLIENT_ID;
const cfSecret = process.env.C1X_UAT_CF_ACCESS_CLIENT_SECRET || process.env.CF_ACCESS_CLIENT_SECRET;
if (cfId && cfSecret) {
  headers['CF-Access-Client-Id'] = cfId;
  headers['CF-Access-Client-Secret'] = cfSecret;
}

// Send the Access token to the UAT site only. Sent everywhere (extraHTTPHeaders), it makes third-party
// hosts such as Google Fonts refuse the request (CORS), which no real visitor would see.
async function addAccessHeaders(context) {
  if (!headers['CF-Access-Client-Id']) return;
  await context.route('**/*', async (route) => {
    const request = route.request();
    if (new URL(request.url()).origin !== site) return route.continue();
    // allHeaders(), not headers(): headers() leaves out ones the browser adds, such as cookies.
    return route.continue({ headers: { ...(await request.allHeaders()), ...headers } });
  });
}

// C1X README "Phones first": phone 375×812 with touch, desktop 1280×800.
const viewports = {
  phone: { viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true },
  desktop: { viewport: { width: 1280, height: 800 } },
};

const browser = await chromium.launch();
const results = [];
for (const [label, options] of Object.entries(viewports)) {
  const context = await browser.newContext(options);
  await addAccessHeaders(context);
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
    const shot = join(outDir, `${label}${path === '/' ? '_root' : path.replace(/[^a-z0-9]+/gi, '_')}.png`);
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

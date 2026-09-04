import { chromium } from 'playwright';

const URL = 'http://127.0.0.1:8080';
const SHOT_DIR = 'screenshots/';

const browser = await chromium.launch({
  channel: 'chrome',
  headless: false,
  args: ['--window-size=1440,900', '--window-position=0,0'],
});
const context = await browser.newContext({
  viewport: { width: 1440, height: 900 },
});
const page = await context.newPage();

const consoleErrors = [];
const netErrors = [];
page.on('console', (msg) => {
  if (msg.type() === 'error' || msg.type() === 'warning') {
    consoleErrors.push(`[${msg.type()}] ${msg.text().slice(0, 400)}`);
  }
});
page.on('pageerror', (err) => consoleErrors.push(`[pageerror] ${String(err).slice(0, 400)}`));
page.on('requestfailed', (req) => netErrors.push(`[reqfailed] ${req.url().slice(0, 200)} ${req.failure()?.errorText}`));
page.on('response', (res) => {
  if (res.status() >= 400) netErrors.push(`[http ${res.status()}] ${res.url().slice(0, 200)}`);
});

console.log('== opening', URL);
await page.goto(URL, { waitUntil: 'domcontentloaded', timeout: 120000 });
console.log('== waiting for Flutter to boot (30s)');
await page.waitForTimeout(30000);

// Screenshot the initial state
await page.screenshot({ path: `${SHOT_DIR}00_initial.png` });

// Dump the semantics tree: nodes with roles/labels that Playwright can target
const tree = await page.evaluate(() => {
  const out = [];
  const walk = (el, depth) => {
    if (depth > 12) return;
    const role = el.getAttribute('role');
    const label = el.getAttribute('aria-label') || '';
    const text = (el.innerText || '').trim().replace(/\s+/g, ' ').slice(0, 60);
    if (role || label || text) {
      out.push(`${'  '.repeat(depth)}[${role || '-'}] "${label || text}"`);
    }
    for (const c of el.children) walk(c, depth + 1);
  };
  walk(document.body, 0);
  return out.slice(0, 400);
});
console.log('== semantics tree (first 400):');
for (const line of tree) console.log(line);
console.log('== tree node count:', tree.length);

console.log('== console errors:', consoleErrors.length);
consoleErrors.slice(0, 20).forEach((e) => console.log('  ', e));
console.log('== network errors:', netErrors.length);
netErrors.slice(0, 20).forEach((e) => console.log('  ', e));

await browser.close();

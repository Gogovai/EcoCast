// Throwaway probe #2: what is the deployed site actually serving?
const { chromium } = require('playwright');

const ORIGIN = 'https://ecocast.vercel.app';

(async () => {
  const browser = await chromium.launch({ headless: true, channel: 'chrome', args: ['--no-sandbox'] });
  const ctx = await browser.newContext({ viewport: { width: 430, height: 932 } });
  const page = await ctx.newPage();

  page.on('console', (m) => console.log(`  console[${m.type()}] ${m.text().slice(0, 200)}`));
  page.on('pageerror', (e) => console.log(`  pageerror ${String(e).split('\n')[0].slice(0, 200)}`));
  page.on('response', (r) => {
    const u = r.url();
    if (/ecocast\.vercel\.app|main\.dart\.js|flutter_bootstrap/.test(u)) {
      console.log(`  resp ${r.status()} ${r.request().method()} ${u.slice(0, 120)}`);
    }
  });

  const resp = await page.goto(`${ORIGIN}/#/home`, { waitUntil: 'domcontentloaded', timeout: 60000 });
  console.log('document status =', resp && resp.status());
  await page.waitForTimeout(12000);

  const info = await page.evaluate(() => ({
    title: document.title,
    url: location.href,
    bodyLen: document.body.innerHTML.length,
    bodySnippet: document.body.innerHTML.slice(0, 600),
    childTags: Array.from(document.body.children).map((c) => c.tagName.toLowerCase()),
    scripts: Array.from(document.querySelectorAll('script')).map((s) => s.getAttribute('src')),
  }));
  console.log(JSON.stringify(info, null, 2));

  await browser.close();
})();

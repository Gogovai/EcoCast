import { launch, boot, shot, clickByText, clickContaining, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page, consoleErrors, netErrors } = await launch({ width: 1440, height: 900 });
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);

const viewports = [
  { name: 'mobile', w: 390, h: 844 },
  { name: 'tablet', w: 768, h: 1024 },
  { name: 'desktop', w: 1440, h: 900 },
];

// For each tab, at each viewport: switch viewport, wait, measure overflow, screenshot.
const tabs = ['Home', 'Discover', 'Live', 'Library', 'Profile'];
for (const vp of viewports) {
  await page.setViewportSize({ width: vp.w, height: vp.h });
  await page.waitForTimeout(1800);
  for (const tab of tabs) {
    try {
      await clickContaining(page, tab, { timeout: 10000 });
      await page.waitForTimeout(2200);
      const overflow = await page.evaluate(() =>
        document.documentElement.scrollWidth > document.documentElement.clientWidth + 5
      );
      const t = await pageText(page);
      const textOk = t.length > 40;
      const hasNav = await page.evaluate(() => {
        const els = [...document.querySelectorAll('flt-semantics')];
        return els.some((e) => {
          const t2 = (e.innerText || '').trim();
          const r = e.getBoundingClientRect();
          return /^(Home|Discover|Live|Library|Profile)$/.test(t2) && r.width > 10;
        });
      });
      const key = `${vp.name}/${tab}`;
      await shot(page, `resp_${vp.name}_${tab}`);
      if (textOk && !overflow && hasNav) pass(`${key}: renders (${t.length} chars, overflow=${overflow})`);
      else fail(`${key}: renders`, `text=${textOk} overflow=${overflow} nav=${hasNav}`);
    } catch (e) {
      fail(`${vp.name}/${tab}`, String(e).split('\n')[0].slice(0, 120));
    }
  }
}

// Also check a pushed detail screen (podcast details) at mobile width.
try {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.waitForTimeout(1500);
  await clickContaining(page, 'Home', { timeout: 10000 });
  await page.waitForTimeout(2000);
  // tap first podcast card on home (any wide node with a podcast title)
  const card = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    for (const el of els) {
      const t = (el.innerText || '');
      const r = el.getBoundingClientRect();
      if (/Stand-Up Hour Comedy|Startup Stories Business|The Future of AI/.test(t) && r.width > 100 && r.width < 200 && r.height > 100) {
        return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
      }
    }
    return null;
  });
  if (card) {
    await page.mouse.click(card.x, card.y);
    await page.waitForTimeout(3000);
    const overflow = await page.evaluate(() =>
      document.documentElement.scrollWidth > document.documentElement.clientWidth + 5
    );
    const t = await pageText(page);
    await shot(page, 'resp_mobile_podcast_detail');
    if (t.length > 40 && !overflow) pass('mobile/podcast detail: renders without overflow');
    else fail('mobile/podcast detail', `text=${t.length} overflow=${overflow}`);
  } else {
    info('mobile/podcast detail: no card found (skip)');
  }
} catch (e) {
  fail('mobile/podcast detail', String(e).split('\n')[0].slice(0, 120));
}

console.log('\n=== RESPONSIVE — ALL SCREENS ===');
R.forEach((r) => console.log(r));
const fails = R.filter((r) => r.startsWith('[FAIL]')).length;
console.log(`\n${R.length - fails}/${R.length} passed`);
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 180)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));
await page.close();

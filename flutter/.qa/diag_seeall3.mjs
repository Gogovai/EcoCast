import { launch, boot, shot, clickByText, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(10000);

// Find the "Trending Podcasts" section node (wide node containing podcast cards).
const sec = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  let best = null, bestArea = 0;
  for (const el of els) {
    const t = (el.innerText || '');
    const r = el.getBoundingClientRect();
    if (/Stand-Up Hour Comedy|Startup Stories Business|Trending Podcasts/.test(t) && r.width > 500 && r.width < 1300 && r.height > 100 && r.height < 400) {
      if (r.width * r.height > bestArea) {
        best = { x: r.x, y: r.y, w: r.width, h: r.height }; bestArea = r.width * r.height;
      }
    }
  }
  return best;
});
console.log('SECTION NODE:', JSON.stringify(sec));
if (sec) {
  // "See all" label sits at the top-right of the section header row.
  const x = sec.x + sec.w - 36;
  const y = sec.y + 14;
  console.log('clicking See all at', x, y);
  await page.mouse.click(x, y);
  await page.waitForTimeout(4000);
  const t = await pageText(page);
  console.log('AFTER CLICK:', t.slice(0, 250));
  await shot(page, 'diag_seeall_after');
  // Filtered view is a pushed route: bottom nav (Home/Discover/Live/Library/Profile)
  // is NOT present, and the page shows a back-chevron header.
  const navPresent = /Home.*Discover.*Live.*Library.*Profile/.test(t.replace(/\n/g, ' '));
  const onFiltered = /Trending Podcasts/.test(t) && !navPresent;
  console.log(onFiltered ? 'NAVIGATED TO FILTERED VIEW' : `STILL ON HOME (nav=${navPresent})`);
}
await page.close();

import { launch, boot, shot, clickByText, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);
console.log('POST-LOGIN TEXT:', (await pageText(page)).slice(0, 200));

// Home: see-all rects + viewport info
const rects = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const out = [];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    if (/See all/i.test(t)) {
      const r = el.getBoundingClientRect();
      out.push({ text: t.slice(0, 50), role: el.getAttribute('role'), x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height) });
    }
  }
  return { vw: window.innerWidth, vh: window.innerHeight, nodes: out };
});
console.log('VIEWPORT:', rects.vw, 'x', rects.vh);
console.log('SEE ALL NODES:');
for (const n of rects.nodes) console.log(' ', JSON.stringify(n));
await shot(page, 'diag_home_rects');
await page.close();

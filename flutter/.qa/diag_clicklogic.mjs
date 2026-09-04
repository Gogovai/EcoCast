import { launch, boot, clickByText, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(10000);

const info = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const out = [];
  for (const el of els) {
    const role = el.getAttribute('role');
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (/See all/i.test(t)) {
      out.push({
        role,
        text: t.slice(0, 45),
        x: Math.round(r.x), y: Math.round(r.y),
        w: Math.round(r.width), h: Math.round(r.height),
        rectOk: r.width > 10 && r.height > 10,
        isButton: role === 'button' || el.getAttribute('flt-tappable') != null,
      });
    }
  }
  return out;
});
console.log('MATCHES FOR "See all":');
for (const m of info) console.log(' ', JSON.stringify(m));
if (info.length === 0) {
  console.log('NO MATCH — dumping all button nodes:');
  const btns = await page.evaluate(() => {
    return [...document.querySelectorAll('flt-semantics')]
      .filter((el) => el.getAttribute('role') === 'button')
      .slice(0, 30)
      .map((el) => {
        const r = el.getBoundingClientRect();
        return `${(el.innerText || '').trim().slice(0, 30)} @${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}`;
      });
  });
  for (const b of btns) console.log('  ', b);
}
await page.close();

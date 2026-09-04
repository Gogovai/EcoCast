import { launch, boot, fillByLabel, clickByText, shot } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

const liveNav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Live' && r.y > 700 && r.width > 10) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return null;
});
await page.mouse.click(liveNav.x, liveNav.y);
await page.waitForTimeout(4000);

// find the + button: unlabeled round button top right
const plus = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && !(e.innerText || '').trim() && r.width >= 20 && r.width <= 70 && r.height >= 20 && r.height <= 70 && r.x > 1100 && r.y < 250;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}` };
});
console.log('Plus btn:', JSON.stringify(plus));
if (plus) {
  await page.mouse.click(plus.x, plus.y);
  await page.waitForTimeout(3000);
  await shot(page, 'dbg_golive_sheet');
  const nodes = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('flt-semantics')) {
      const r = el.getBoundingClientRect();
      const role = el.getAttribute('role');
      const t = (el.innerText || '').trim();
      if (r.width > 5 && r.height > 5 && r.y > 100) {
        out.push(`${role || '-'} | ${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)} | ${t.slice(0, 45)}`);
      }
    }
    return out.slice(0, 70);
  });
  console.log('--- AFTER PLUS CLICK ---');
  nodes.forEach((n) => console.log(n));
}
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 5).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

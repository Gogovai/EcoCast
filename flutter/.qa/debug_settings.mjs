import { launch, boot, fillByLabel, clickByText, shot } from './helpers.mjs';

const EMAIL = 'qa.accept.1786866520023@echocast.app';
const PWD = 'QaPass!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

const profileNav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Profile' && r.y > 700 && r.width > 10) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return null;
});
await page.mouse.click(profileNav.x, profileNav.y);
await page.waitForTimeout(4000);
await page.mouse.click(1230, 32);
await page.waitForTimeout(4000);
await shot(page, 'dbg_settings');

const nodes = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('flt-semantics')) {
    const r = el.getBoundingClientRect();
    const role = el.getAttribute('role');
    const label = el.getAttribute('aria-label');
    const t = (el.innerText || '').trim();
    if (r.width > 5 && r.height > 5) {
      out.push(`${role || '-'} | ${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)} | label=${(label || '').slice(0, 25)} | ${t.slice(0, 45)}`);
    }
  }
  return out.slice(0, 80);
});
console.log('--- SETTINGS SEMANTICS ---');
nodes.forEach((n) => console.log(n));
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

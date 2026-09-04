import { launch, boot, fillByLabel, clickByText, shot } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

// settings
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

// full scroll through settings, collecting every unique row label
const labels = new Set();
for (let i = 0; i < 10; i++) {
  const found = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('flt-semantics')) {
      const r = el.getBoundingClientRect();
      const t = (el.innerText || '').trim();
      if (r.width > 5 && r.height > 5 && r.y > 0 && r.y < 900 && t.length < 60) out.push(t);
    }
    return out;
  });
  found.forEach((f) => labels.add(f.split('\n')[0]));
  await page.mouse.move(700, 450);
  await page.mouse.wheel(0, 400);
  await page.waitForTimeout(600);
}
console.log('--- ALL SETTINGS ROW LABELS (first words) ---');
[...labels].forEach((l) => console.log(' ', l.slice(0, 50)));
console.log('Has Wallet:', [...labels].some((l) => /^Wallet/.test(l)));
console.log('Has Withdrawals:', [...labels].some((l) => /^Withdrawals/.test(l)));
console.log('Has Creator Dashboard:', [...labels].some((l) => /^Creator Dashboard/.test(l)));
await shot(page, 'dbg_settings_wallet');

// back to profile, check Support Creator
await page.goBack().catch(() => {});
await page.waitForTimeout(3000);
await page.goBack().catch(() => {});
await page.waitForTimeout(3000);
const profileLabels = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('flt-semantics')) {
    const r = el.getBoundingClientRect();
    const t = (el.innerText || '').trim();
    if (r.width > 5 && r.height > 5 && r.y < 700 && t.length < 60) out.push(t);
  }
  return out;
});
console.log('--- PROFILE LABELS ---');
profileLabels.slice(0, 20).forEach((l) => console.log(' ', l.slice(0, 50)));
console.log('Has Support Creator:', profileLabels.some((l) => /Support Creator/.test(l)));
await shot(page, 'dbg_profile_wallet');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 5).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

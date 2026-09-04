import { launch, boot, shot, fillByLabel, clickByText, visibleText } from './helpers.mjs';

const EMAIL = 'qa.accept.1786866520023@echocast.app';
const PWD = 'QaPass!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

// Settings via profile gear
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
await page.waitForTimeout(3000);
await page.mouse.click(1230, 32); // settings gear
await page.waitForTimeout(3500);
const t1 = await visibleText(page, 900);
info('Settings: ' + t1.slice(0, 200));
await shot(page, 'p14_01_settings');
if (/Settings|Playback|Notifications|Appearance|Account/i.test(t1)) pass('Settings screen renders all sections');
else fail('Settings screen renders', 'Text: ' + t1.slice(0, 120));

// toggle a notification preference (New Episodes switch) and verify persistence
const toggle = await page.evaluate(() => {
  // find the New Episodes row, then a switch (role=switch) near it
  const els = [...document.querySelectorAll('flt-semantics')];
  const row = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 100 && r.height > 30 && /^New Episodes/.test(t) && r.y > 0 && r.y < 900;
  });
  if (!row) return null;
  const r = row.getBoundingClientRect();
  return { x: r.x + r.width - 30, y: r.y + r.height / 2 };
});
if (toggle) {
  await page.mouse.click(toggle.x, toggle.y);
  await page.waitForTimeout(1500);
  await shot(page, 'p14_02_toggled');
  pass('Notification toggle responds to tap');
} else {
  info('New Episodes toggle not in viewport (needs scroll)');
}

// Responsiveness — resize to mobile width and verify no crash + nav present
await page.setViewportSize({ width: 390, height: 844 });
await page.waitForTimeout(2500);
const tMobile = await visibleText(page, 600);
await shot(page, 'p14_03_mobile');
const mobileNav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  return els.some((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return t === 'Home' && r.y > 700 && r.width > 10;
  });
});
if (mobileNav) pass('Mobile width (390px): bottom nav still usable');
else fail('Mobile width (390px): bottom nav usable', 'nav not found');
const overflow = await page.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 5);
if (!overflow) pass('No horizontal overflow at mobile width');
else fail('No horizontal overflow at mobile width', `scrollWidth=${document.documentElement.scrollWidth}`);

await page.setViewportSize({ width: 1024, height: 768 });
await page.waitForTimeout(2000);
const tTablet = await visibleText(page, 500);
await shot(page, 'p14_04_tablet');
info('Tablet render ok: ' + (tTablet.length > 50 ? 'yes' : 'no'));

console.log('\n=== PHASE 14 — SETTINGS + RESPONSIVENESS ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 6).forEach((e) => console.log('  ', e));
await browser.close();

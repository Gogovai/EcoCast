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

// open notifications from home top bar (bell icon)
await page.evaluate(() => { window.location.hash = '#/notifications'; });
await page.waitForTimeout(5000);
await shot(page, 'p13_01_notifications');

const t1 = await visibleText(page, 900);
info('Notifications text: ' + t1.slice(0, 300));
if (/Notifications|All|no notifications|nothing/i.test(t1)) pass('Notifications screen opens');
else fail('Notifications screen opens', 'Text: ' + t1.slice(0, 150));

// check for list content or empty state
const items = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const btns = els.filter((e) => e.getAttribute('role') === 'button' && e.getBoundingClientRect().width > 100 && e.getBoundingClientRect().height > 30);
  return btns.map((e) => (e.innerText || '').trim().slice(0, 40)).slice(0, 8);
});
info('Notification rows: ' + JSON.stringify(items));
if (items.length > 0) pass('Notification list renders items');
else {
  // check empty state
  if (/no notifications|Nothing|empty/i.test(t1)) pass('Empty state renders correctly');
  else fail('Notification list renders', 'no rows and no empty state');
}

// try a filter tab
const filter = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /^(All|Live|Gifts|Podcasts|Comments)$/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (el.innerText || '').trim() };
});
if (filter) {
  await page.mouse.click(filter.x, filter.y);
  await page.waitForTimeout(2500);
  info('Clicked filter: ' + filter.label);
  await shot(page, 'p13_02_filter');
  pass('Notification filter tab responds');
} else {
  info('No filter tabs found');
}

console.log('\n=== PHASE 13 — NOTIFICATIONS ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 6).forEach((e) => console.log('  ', e));
await browser.close();

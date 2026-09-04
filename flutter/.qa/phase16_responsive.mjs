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

const viewports = [
  { name: 'mobile 390', w: 390, h: 844 },
  { name: 'tablet 768', w: 768, h: 1024 },
  { name: 'laptop 1280', w: 1280, h: 800 },
  { name: 'desktop 1920', w: 1920, h: 1080 },
];

for (const vp of viewports) {
  await page.setViewportSize({ width: vp.w, height: vp.h });
  await page.waitForTimeout(2200);
  const t = await visibleText(page, 500);
  const overflow = await page.evaluate(() =>
    document.documentElement.scrollWidth > document.documentElement.clientWidth + 5
  );
  const nav = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    return els.some((e) => {
      const t2 = (e.innerText || '').trim();
      const r = e.getBoundingClientRect();
      return t2 === 'Home' && r.y > 700 && r.width > 10;
    });
  });
  await shot(page, 'p16_' + vp.name.replace(/ /g, '_'));
  const content = t.length > 80;
  info(`${vp.name}: text=${t.length}chars overflow=${overflow} nav=${nav}`);
  if (content && !overflow) pass(`${vp.name}: renders without overflow`);
  else fail(`${vp.name}: renders without overflow`, `content=${content} overflow=${overflow}`);
  if (nav || vp.w >= 768) pass(`${vp.name}: navigation usable (nav=${nav})`);
  else fail(`${vp.name}: navigation usable`, 'bottom nav not found at this width');
}

console.log('\n=== PHASE 16 — RESPONSIVENESS ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 6).forEach((e) => console.log('  ', e));
await browser.close();

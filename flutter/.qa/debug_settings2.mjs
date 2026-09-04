import { launch, boot, fillByLabel, clickByText, shot } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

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
await shot(page, 'dbg_settings_top');

// scroll down in steps, dumping what appears
for (let i = 0; i < 6; i++) {
  await page.mouse.move(700, 450);
  await page.mouse.wheel(0, 500);
  await page.waitForTimeout(800);
  const nodes = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('flt-semantics')) {
      const r = el.getBoundingClientRect();
      const role = el.getAttribute('role');
      const t = (el.innerText || '').trim();
      if (role === 'button' && r.width > 5 && r.height > 5 && r.y > 0 && r.y < 900) {
        out.push(`${Math.round(r.y)} | ${t.slice(0, 45)}`);
      }
    }
    return out;
  });
  console.log(`\n--- scroll step ${i + 1} (buttons) ---`);
  nodes.forEach((n) => console.log(n));
  const hit = nodes.some((n) => /Wallet/.test(n));
  if (hit) break;
}
await shot(page, 'dbg_settings_scrolled');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 5).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

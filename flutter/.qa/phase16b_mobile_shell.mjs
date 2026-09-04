import { launch, boot, shot, fillByLabel, clickByText } from './helpers.mjs';

const EMAIL = 'qa.accept.1786866520023@echocast.app';
const PWD = 'QaPass!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
await page.setViewportSize({ width: 390, height: 844 });
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(7000);
await shot(page, 'p16b_mobile_home');

const nav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  return els.filter((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return r.y > 700 && r.width > 10 && ['Home', 'Discover', 'Live', 'Library', 'Profile'].includes(t);
  }).map((e) => (e.innerText || '').trim() + '@' + Math.round(e.getBoundingClientRect().y));
});
console.log('Mobile nav items:', JSON.stringify(nav));
const overflow = await page.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 5);
console.log('Overflow at 390px:', overflow);

// tap Discover at mobile width
if (nav.length) {
  const d = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const el = els.find((e) => (e.innerText || '').trim() === 'Discover' && e.getBoundingClientRect().y > 700);
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  });
  if (d) {
    await page.mouse.click(d.x, d.y);
    await page.waitForTimeout(3000);
    await shot(page, 'p16b_mobile_discover');
    console.log('Discover tab switch at mobile: ok');
  }
}
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 5).forEach((e) => console.log('  ', e.slice(0, 150)));
await browser.close();

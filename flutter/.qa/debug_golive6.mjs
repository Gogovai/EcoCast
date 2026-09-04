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

const plus = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && !(e.innerText || '').trim() && r.width >= 20 && r.width <= 70 && r.height >= 20 && r.height <= 70 && r.x > 1100 && r.y < 250;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
await page.mouse.click(plus.x, plus.y);
await page.waitForTimeout(3000);

const counter = () => page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  return els.map((e) => (e.innerText || '').trim()).find((t) => /characters remaining/.test(t)) || null;
});
console.log('Before typing:', await counter());
await page.mouse.click(724, 462);
await page.waitForTimeout(800);
await page.keyboard.type('QA Browser Test Room', { delay: 40 });
await page.waitForTimeout(800);
console.log('After typing:', await counter());
await page.keyboard.press('Enter');
await page.waitForTimeout(800);
console.log('After Enter:', await counter());

// also check the Topic label node for value text
const topicVal = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    if (t.startsWith('QA Browser')) return t.slice(0, 40);
  }
  return null;
});
console.log('Topic value node:', JSON.stringify(topicVal));
await shot(page, 'dbg_golive_counter');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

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

// dump all input/textarea elements in DOM (Flutter web uses hidden inputs)
const inputs = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('input, textarea')) {
    const r = el.getBoundingClientRect();
    out.push({ tag: el.tagName, type: el.type || '', value: (el.value || '').slice(0, 30), x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height), cls: (el.className || '').toString().slice(0, 40) });
  }
  return out;
});
console.log('DOM inputs:', JSON.stringify(inputs, null, 1));

// try typing via the DOM input directly
const first = inputs.find((i) => i.w > 50);
if (first) {
  await page.evaluate(() => {
    const el = document.querySelector('input, textarea');
    el.focus();
  });
  await page.waitForTimeout(500);
  await page.keyboard.type('QA Browser Test Room', { delay: 30 });
  await page.waitForTimeout(800);
  const val = await page.evaluate(() => {
    const el = document.querySelector('input, textarea');
    return el ? el.value : null;
  });
  console.log('After typing, first input value:', JSON.stringify(val));
  const inSem = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    return els.some((e) => /QA Browser Test Room/.test(e.innerText || ''));
  });
  console.log('In semantics tree:', inSem);
}
await shot(page, 'dbg_golive_input');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

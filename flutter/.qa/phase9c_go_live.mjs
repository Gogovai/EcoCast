import { launch, boot, shot, fillByLabel, clickByText, visibleText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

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

// Live tab
const liveNav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Live' && r.y > 700 && r.width > 10) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return null;
});
if (liveNav) await page.mouse.click(liveNav.x, liveNav.y);
await page.waitForTimeout(4000);

// Go Live = unlabeled round + icon top-right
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
if (!plus) {
  console.log('Go Live + icon not found');
  await browser.close();
  process.exit(0);
}
info('Go Live + icon: ' + JSON.stringify(plus));
await page.mouse.click(plus.x, plus.y);
await page.waitForTimeout(3000);
await shot(page, 'p9c_02_setup');

// sheet present?
const sheetText = await visibleText(page, 700);
if (/Set up your room/.test(sheetText)) pass('Go Live setup sheet opens for creator');
else fail('Go Live setup sheet opens', 'Text: ' + sheetText.slice(0, 120));

// fill the Topic field — first text field in the sheet (the "60 characters remaining" block area)
const topic = await page.evaluate(() => {
  const els = [...document.querySelectorAll('input, textarea')];
  const el = els.find((e) => {
    const r = e.getBoundingClientRect();
    return r.width > 10 && r.height > 10 && r.y > 350 && r.y < 520;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (topic) {
  await page.mouse.click(topic.x, topic.y);
  await page.waitForTimeout(600);
  await page.keyboard.type('QA Browser Test Room');
  await page.waitForTimeout(600);
  info('Topic typed');
  await shot(page, 'p9c_03_filled');
} else {
  info('Topic field not found');
}

// pick a category chip (Technology)
const cat = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && t === 'Technology' && r.y > 600;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (cat) {
  await page.mouse.click(cat.x, cat.y);
  await page.waitForTimeout(600);
  info('Category selected');
}

// submit — Go Live button at bottom of sheet (~695,834 in 1440x900)
const submit = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return t === 'Go Live' && r.width > 30 && r.height > 15 && r.y > 750;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (submit) {
  info('Submit at: ' + JSON.stringify(submit));
  await page.mouse.click(submit.x, submit.y);
  await page.waitForTimeout(8000);
  const t = await visibleText(page, 900);
  info('After create: ' + t.slice(0, 350));
  await shot(page, 'p9c_04_room');
  if (/Say something|Listeners|Host|Chat|Raise hand|Leave/i.test(t)) pass('Room created and entered as host');
  else if (/Could not go live/.test(t)) fail('Room created', 'error: ' + t.slice(0, 150));
  else info('Room entry text: ' + t.slice(0, 150));
} else {
  info('Submit button not found at bottom of sheet');
}

console.log('\n=== PHASE 9c — GO LIVE (HOST) ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 6).forEach((e) => console.log('  ', e));
await browser.close();

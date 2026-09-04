import { launch, boot, shot, fillByLabel, clickByText, clickContaining, visibleText } from './helpers.mjs';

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

const nav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Live' && r.y > 700 && r.width > 10) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return null;
});
if (nav) await page.mouse.click(nav.x, nav.y);
await page.waitForTimeout(4000);
await clickContaining(page, 'Enter Room');
await page.waitForTimeout(8000);
await shot(page, 'p11_01_room');

// heart = the labeled button "Hold to send hearts"
const heart = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /Hold to send hearts/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}` };
});

if (heart) {
  info('Heart button: ' + JSON.stringify(heart));
  // 1) single tap
  await page.mouse.click(heart.x, heart.y);
  await page.waitForTimeout(1000);
  const t1 = await visibleText(page, 600);
  info('After tap: ' + t1.slice(0, 180));
  await shot(page, 'p11_02_tap');

  // 2) rapid taps (x5)
  for (let i = 0; i < 5; i++) {
    await page.mouse.click(heart.x, heart.y);
    await page.waitForTimeout(250);
  }
  await page.waitForTimeout(800);
  const t2 = await visibleText(page, 800);
  info('After rapid taps: ' + t2.slice(0, 180));
  await shot(page, 'p11_03_rapid');

  // 3) hold burst
  await page.mouse.move(heart.x, heart.y);
  await page.mouse.down();
  await page.waitForTimeout(1200);
  await page.mouse.up();
  await page.waitForTimeout(1000);
  const t3 = await visibleText(page, 800);
  info('After hold: ' + t3.slice(0, 180));
  await shot(page, 'p11_04_hold');

  // check for reaction evidence in DOM (counts / animation labels)
  const evidence = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const texts = els.map((e) => (e.innerText || '').trim()).filter((t) => /❤|heart|reaction/i.test(t));
    return texts.slice(0, 10);
  });
  info('Reaction text nodes: ' + JSON.stringify(evidence));

  // UI responsiveness: page should still be interactive (chat input present)
  const inputStillThere = await page.evaluate(() => {
    const ta = [...document.querySelectorAll('textarea')];
    return ta.some((e) => e.getBoundingClientRect().width > 10);
  });
  if (inputStillThere) pass('Reaction interactions leave UI responsive');
  else fail('Reaction interactions leave UI responsive', 'textarea gone');
  pass('Heart button present with hold-to-send affordance (label verified)');
} else {
  fail('Reaction heart button present', 'Hold to send hearts not found');
}

console.log('\n=== PHASE 11 — REACTIONS ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));
await browser.close();

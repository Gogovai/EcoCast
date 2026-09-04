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

// find the Topic TextField (input near y 425) and type slowly
const topic = await page.evaluate(() => {
  const els = [...document.querySelectorAll('input, textarea')];
  const el = els.find((e) => {
    const r = e.getBoundingClientRect();
    return r.width > 50 && r.height > 10 && r.y > 380 && r.y < 520;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}` };
});
console.log('Topic field:', JSON.stringify(topic));
if (topic) {
  await page.mouse.click(topic.x, topic.y);
  await page.waitForTimeout(800);
  await page.keyboard.type('QA Browser Test Room', { delay: 50 });
  await page.waitForTimeout(800);
}
// verify the text landed — check for a text node containing QA Browser
const landed = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  return els.some((e) => /QA Browser Test Room/.test(e.innerText || ''));
});
console.log('Title landed in semantics:', landed);
await shot(page, 'dbg_golive_filled');

// now find the submit — search all nodes with text exactly 'Go Live' and y > 750
const submit = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return t === 'Go Live' && r.width > 30 && r.height > 15 && r.y > 700;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}` };
});
console.log('Submit:', JSON.stringify(submit));
if (submit) {
  await page.mouse.click(submit.x, submit.y);
  await page.waitForTimeout(8000);
  const nodes = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('flt-semantics')) {
      const r = el.getBoundingClientRect();
      const t = (el.innerText || '').trim();
      if (r.width > 5 && r.height > 5 && r.y > 100 && t.length < 80) out.push(`${Math.round(r.y)} | ${t.slice(0, 60)}`);
    }
    return out.slice(0, 50);
  });
  console.log('--- AFTER SUBMIT ---');
  nodes.forEach((n) => console.log(n));
}
await shot(page, 'dbg_golive_after');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

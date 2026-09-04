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

const reqs = [];
page.on('request', (r) => {
  const u = r.url();
  if (u.includes('supabase.co') && r.method() !== 'GET') reqs.push(r.method() + ' ' + u.replace('https://rxhtbajuimtfnjbqhfji.supabase.co', ''));
});

const counter = () => page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    if (t.includes('characters remaining')) return t;
  }
  return null;
});
console.log('Counter before:', await counter());
await fillByLabel(page, 'Topic', 'QA Browser Test Room');
await page.waitForTimeout(1000);
console.log('Counter after fill:', await counter());

// pick Technology category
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
if (cat) { await page.mouse.click(cat.x, cat.y); await page.waitForTimeout(500); }

// re-locate submit AFTER fill (layout may shift)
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
  await page.waitForTimeout(9000);
}
console.log('Supabase writes:', JSON.stringify(reqs.filter((r) => !r.includes('get_featured_collections')), null, 1));
await shot(page, 'dbg_golive7_after');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

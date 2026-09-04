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

// track RPC calls
const rpcCalls = [];
page.on('request', (req) => {
  if (req.url().includes('/rpc/')) rpcCalls.push(req.url().split('/rpc/')[1] + ' ' + req.method());
});

// try label-based fills
try { await fillByLabel(page, 'Topic', 'QA Browser Test Room'); console.log('fill Topic: ok'); } catch (e) { console.log('fill Topic failed:', String(e).split('\n')[0]); }
await page.waitForTimeout(800);
try { await fillByLabel(page, 'Description', 'Automated browser acceptance test room'); console.log('fill Desc: ok'); } catch (e) { console.log('fill Desc failed:', String(e).split('\n')[0]); }
await page.waitForTimeout(800);
await shot(page, 'dbg_golive_filled2');

const submit = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return t === 'Go Live' && r.width > 30 && r.height > 15 && r.y > 700;
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
console.log('Submit:', JSON.stringify(submit));
if (submit) {
  await page.mouse.click(submit.x, submit.y);
  await page.waitForTimeout(8000);
  console.log('RPC calls during flow:', JSON.stringify(rpcCalls));
  const nodes = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('flt-semantics')) {
      const r = el.getBoundingClientRect();
      const t = (el.innerText || '').trim();
      if (r.width > 5 && r.height > 5 && r.y > 100 && t.length < 80) out.push(`${Math.round(r.y)} | ${t.slice(0, 60)}`);
    }
    return out.slice(0, 40);
  });
  console.log('--- AFTER SUBMIT ---');
  nodes.forEach((n) => console.log(n));
}
await shot(page, 'dbg_golive_after2');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

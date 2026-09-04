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
page.on('response', async (res) => {
  const u = res.url();
  if (u.includes('live_audio_rooms') || u.includes('rpc/')) {
    let body = '';
    try { body = (await res.text()).slice(0, 200); } catch {}
    console.log(`RESP ${res.status()} ${u.replace('https://rxhtbajuimtfnjbqhfji.supabase.co', '')} ${body}`);
  }
});

await fillByLabel(page, 'Topic', 'QA Browser Test Room');
await page.waitForTimeout(800);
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
if (cat) { await page.mouse.click(cat.x, cat.y); await page.waitForTimeout(400); }

const loc = page.locator('flt-semantics').filter({ hasText: /^Go Live$/ }).last();
await loc.click({ force: true, timeout: 5000 });
// capture text rapidly
for (const ms of [800, 2000]) {
  await page.waitForTimeout(ms);
  const t = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const all = els.map((e) => (e.innerText || '').trim()).filter((x) => x.length > 0 && x.length < 120);
    return [...new Set(all)].join(' | ').slice(0, 500);
  });
  console.log(`TEXT t+${ms}: ${t.slice(0, 400)}`);
}
await page.waitForTimeout(3000);
console.log('All writes:', JSON.stringify(reqs.filter((r) => !r.includes('get_featured_collections')), null, 1));
await shot(page, 'dbg_golive13_after');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 150)));
await browser.close();

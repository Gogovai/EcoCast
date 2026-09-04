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

await fillByLabel(page, 'Topic', 'QA Browser Test Room');
await page.waitForTimeout(800);

// locator-based click with force on the element whose innerText is exactly 'Go Live'
const loc = page.locator('flt-semantics').filter({ hasText: /^Go Live$/ }).last();
const cnt = await loc.count();
console.log('Locator count:', cnt);
if (cnt > 0) {
  try {
    await loc.click({ force: true, timeout: 5000 });
    console.log('locator click ok');
  } catch (e) {
    console.log('locator click failed:', String(e).split('\n')[0]);
    // fallback: position click via boundingBox
    const box = await loc.boundingBox();
    if (box) {
      console.log('bbox:', JSON.stringify(box));
      await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
    }
  }
  await page.waitForTimeout(9000);
}
console.log('Supabase writes:', JSON.stringify(reqs.filter((r) => !r.includes('get_featured_collections')), null, 1));
await shot(page, 'dbg_golive11_after');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 150)));
await browser.close();

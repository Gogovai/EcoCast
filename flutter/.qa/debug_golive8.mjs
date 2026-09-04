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
await page.waitForTimeout(1000);

// use Playwright locator click on the flt-semantics node containing exactly 'Go Live' at the bottom
const clicked = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  // find the innermost node with exactly 'Go Live' text near the bottom
  let best = null;
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Go Live' && r.width > 10 && r.height > 10 && r.y > 700) {
      if (!best || r.width * r.height < best.area) best = { x: r.x + r.width / 2, y: r.y + r.height / 2, area: r.width * r.height };
    }
  }
  return best;
});
console.log('Submit target:', JSON.stringify(clicked));
if (clicked) {
  await page.mouse.click(clicked.x, clicked.y);
  await page.waitForTimeout(4000);
  // check if sheet is still open (Go Live sheet marker)
  const sheetOpen = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    return els.some((e) => /Set up your room/.test(e.innerText || ''));
  });
  console.log('Sheet still open after click:', sheetOpen);
  await page.waitForTimeout(5000);
}
console.log('Supabase writes:', JSON.stringify(reqs.filter((r) => !r.includes('get_featured_collections')), null, 1));
await shot(page, 'dbg_golive8_after');
console.log('Console errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 150)));
await browser.close();

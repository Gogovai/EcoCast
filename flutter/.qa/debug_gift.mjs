import { launch, boot, fillByLabel, clickByText, clickContaining, dumpTree } from './helpers.mjs';

const { browser, page } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', 'qa.accept.1786866520023@echocast.app');
await fillByLabel(page, 'Password', 'QaPass!2026');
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
// gift button = first unlabeled button right of textarea
const giftBtn = await page.evaluate(() => {
  const ta = [...document.querySelectorAll('textarea')].find((e) => { const r = e.getBoundingClientRect(); return r.width > 10 && r.height > 10; });
  if (!ta) return null;
  const tr = ta.getBoundingClientRect();
  const rightOf = [...document.querySelectorAll('flt-semantics')].filter((el) => {
    const r = el.getBoundingClientRect();
    const role = el.getAttribute('role');
    return role === 'button' && r.width > 10 && r.height > 10 && Math.abs(r.y - tr.y) < 60 && r.x >= tr.x + tr.width - 4;
  });
  const unlabeled = rightOf.filter((el) => !(el.innerText || '').trim());
  const target = unlabeled[0] || rightOf[0];
  if (!target) return null;
  const r = target.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (giftBtn) await page.mouse.click(giftBtn.x, giftBtn.y);
await page.waitForTimeout(3000);
console.log('== GIFT SHEET TREE:');
console.log((await dumpTree(page, 100)).join('\n'));
await browser.close();

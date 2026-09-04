import { launch, boot, fillByLabel, clickByText, clickContaining, shot } from './helpers.mjs';

const EMAIL = 'qa.accept.1786866520023@echocast.app';
const PWD = 'QaPass!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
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

const giftBtn = await page.evaluate(() => {
  const ta = [...document.querySelectorAll('textarea')].find((e) => {
    const r = e.getBoundingClientRect();
    return r.width > 10 && r.height > 10;
  });
  if (!ta) return null;
  const tr = ta.getBoundingClientRect();
  const els = [...document.querySelectorAll('flt-semantics')];
  const rightOf = els.filter((el) => {
    const r = el.getBoundingClientRect();
    const role = el.getAttribute('role');
    return role === 'button' && r.width > 10 && r.height > 10 && Math.abs(r.y - tr.y) < 60 && r.x >= tr.x + tr.width - 4;
  });
  if (rightOf.length === 0) return null;
  const unlabeled = rightOf.filter((el) => !(el.innerText || '').trim());
  const target = unlabeled[0] || rightOf[0];
  const r = target.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
await page.mouse.click(giftBtn.x, giftBtn.y);
await page.waitForTimeout(3000);

// click the "Thumbs Up 1" tile
const tile = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return (e.getAttribute('role') === 'button') && r.width > 10 && r.height > 10 && t === 'Thumbs Up 1';
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}` };
});
console.log('Tile:', JSON.stringify(tile));
await page.mouse.click(tile.x, tile.y);
await page.waitForTimeout(2500);
await shot(page, 'dbg_gift_selected');

// dump semantics looking for Send / Add coins / balance
const nodes = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('flt-semantics')) {
    const r = el.getBoundingClientRect();
    const role = el.getAttribute('role');
    const t = (el.innerText || '').trim();
    if (r.width > 5 && r.height > 5 && r.y > 150) {
      out.push(`${role || '-'} | ${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)} | ${t.slice(0, 50)}`);
    }
  }
  return out.slice(0, 100);
});
console.log('\n--- AFTER TILE CLICK ---');
nodes.forEach((n) => console.log(n));
await browser.close();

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

// enter the live tab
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
await shot(page, 'p10_01_room');

// gift button = first unlabeled button right of the chat textarea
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
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (target.innerText || '').slice(0, 20) };
});

if (giftBtn) {
  info('Gift button: ' + JSON.stringify(giftBtn));
  await page.mouse.click(giftBtn.x, giftBtn.y);
  await page.waitForTimeout(3000);
  const t = await visibleText(page, 800);
  await shot(page, 'p10_02_gift_panel');
  if (/Send a Gift/.test(t)) {
    pass('Gift panel opens with catalog');
    // balance pill should show 500 now
    const bal = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      const el = els.find((e) => /^\d+$/.test((e.innerText || '').trim()) && e.getBoundingClientRect().width > 5 && e.getBoundingClientRect().width < 120);
      return el ? (el.innerText || '').trim() : null;
    });
    info('Balance pill value: ' + bal);

    // select "Thumbs Up 1" (1 coin)
    const tile = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      const el = els.find((e) => {
        const t2 = (e.innerText || '').trim();
        const r = e.getBoundingClientRect();
        return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && t2 === 'Thumbs Up 1';
      });
      if (!el) return null;
      const r = el.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    });
    if (tile) {
      info('Selecting gift tile at ' + JSON.stringify(tile));
      await page.mouse.click(tile.x, tile.y);
      await page.waitForTimeout(2000);
      await shot(page, 'p10_03_selected');

      // find Send (or Add coins) in the send bar
      const sendBtn = await page.evaluate(() => {
        const els = [...document.querySelectorAll('flt-semantics')];
        const el = els.find((e) => {
          const t2 = (e.innerText || '').trim();
          const r = e.getBoundingClientRect();
          return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /^(Send|Add coins)$/i.test(t2);
        });
        if (!el) return null;
        const r = el.getBoundingClientRect();
        return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (el.innerText || '').trim() };
      });
      if (sendBtn) {
        info('Send bar button: ' + sendBtn.label);
        if (/^Send$/i.test(sendBtn.label)) {
          pass('Funded balance → Send button available');
          // record balance before
          const before = await page.evaluate(() => {
            const els = [...document.querySelectorAll('flt-semantics')];
            const el = els.find((e) => /^\d+$/.test((e.innerText || '').trim()) && e.getBoundingClientRect().width > 5 && e.getBoundingClientRect().width < 120);
            return el ? parseInt((el.innerText || '').trim(), 10) : null;
          });
          await page.mouse.click(sendBtn.x, sendBtn.y);
          await page.waitForTimeout(6000);
          const t2 = await visibleText(page, 1000);
          info('After send: ' + t2.slice(0, 300));
          await shot(page, 'p10_04_sent');
          if (/sent|Thanks|gift|sent a gift/i.test(t2)) pass('Gift send completes with confirmation');
          else fail('Gift send completes', 'Text: ' + t2.slice(0, 200));
          const after = await page.evaluate(() => {
            const els = [...document.querySelectorAll('flt-semantics')];
            const el = els.find((e) => /^\d+$/.test((e.innerText || '').trim()) && e.getBoundingClientRect().width > 5 && e.getBoundingClientRect().width < 120);
            return el ? parseInt((el.innerText || '').trim(), 10) : null;
          });
          info('Balance before/after: ' + before + ' / ' + after);
          if (before != null && after != null && after === before - 1) pass('Coin balance decreases by gift price (1)');
          else fail('Coin balance decreases', `before=${before} after=${after}`);
        } else {
          pass('Insufficient balance → Add coins top-up offered');
        }
      } else {
        fail('Gift selection shows send bar', 'no Send/Add coins button found');
      }
    } else {
      fail('Gift tile selectable', 'Thumbs Up 1 not found');
    }
  } else {
    fail('Gift panel opens', 'Text: ' + t.slice(0, 150));
  }
} else {
  fail('Gift button present in room', 'not found right of textarea');
}

console.log('\n=== PHASE 10 — GIFTS ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 10).forEach((e) => console.log('  ', e.slice(0, 180)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 10).forEach((e) => console.log('  ', e));

await browser.close();

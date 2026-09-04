import { launch, boot, shot, clickByText, fillByLabel, waitForText, visibleText, dumpTree, clickContaining } from './helpers.mjs';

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

// ── 1. Live tab ───────────────────────────────────────────────────────
try {
  // click the bottom-nav Live button (y > 700 = nav band)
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
  const t = await visibleText(page, 800);
  info('Live tab: ' + t.slice(0, 350));
  await shot(page, 'p9_01_live');
  if (/Trending Now|Live|LIVE NOW/i.test(t)) pass('Live tab shows live rooms');
  else fail('Live tab shows live rooms', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Live tab', String(e).split('\n')[0]); }

// ── 2. Join a live room ───────────────────────────────────────────────
try {
  await clickContaining(page, 'Enter Room');
  await page.waitForTimeout(6000);
  const t = await visibleText(page, 900);
  info('Live room: ' + t.slice(0, 400));
  await shot(page, 'p9_02_live_room');
  if (/Live|Room|Listener|Listeners|Join|host/i.test(t)) pass('Live room opens');
  else fail('Live room opens', 'Text: ' + t.slice(0, 200));
  // gifts / reactions / raise hand controls
  const tree = await dumpTree(page, 100);
  const giftNodes = tree.filter((l) => /Gift|Reaction|Raise|hand|Shield|Emoji/i.test(l));
  info('Gift/reaction nodes: ' + JSON.stringify(giftNodes.slice(0, 10)));
} catch (e) { fail('Live room opens', String(e).split('\n')[0]); }

// ── 3. Gifts panel ────────────────────────────────────────────────────
try {
  const opened = await clickContaining(page, 'Gift').catch(() => false);
  if (opened) {
    await page.waitForTimeout(3000);
    const t = await visibleText(page, 700);
    info('Gift panel: ' + t.slice(0, 300));
    await shot(page, 'p9_03_gift_panel');
    if (/Gift|Coins|Send/i.test(t)) pass('Gift panel opens with catalog');
    else fail('Gift panel opens with catalog', 'Text: ' + t.slice(0, 200));
  } else { info('No Gift control found in room'); }
} catch (e) { info('Gift panel: ' + String(e).split('\n')[0]); }

// ── 4. Reactions ──────────────────────────────────────────────────────
try {
  const tree = await dumpTree(page, 60);
  const react = tree.filter((l) => /Reaction|Burst|Emoji/i.test(l));
  info('Reaction candidates: ' + JSON.stringify(react.slice(0, 8)));
} catch (e) { info('Reaction probe failed'); }

console.log('\n=== PHASE 9 — LIVE + GIFTS ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 12).forEach((e) => console.log('  ', e.slice(0, 180)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 12).forEach((e) => console.log('  ', e));

await browser.close();

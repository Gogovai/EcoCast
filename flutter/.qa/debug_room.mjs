import { launch, boot, shot, fillByLabel, clickByText, clickContaining, dumpTree, pageText } from './helpers.mjs';

const { browser, page, consoleErrors, netErrors } = await launch();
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
console.log('== LIVE TAB:', (await pageText(page)).slice(0, 400));

// Enter Room — the room card's button
const entered = await clickContaining(page, 'Enter Room').catch(() => false);
await page.waitForTimeout(10000);
console.log('== ROOM TEXT:', (await pageText(page)).slice(0, 700));
console.log('== ROOM TREE:');
console.log((await dumpTree(page, 120)).join('\n'));
console.log('== CONSOLE:', consoleErrors.length);
consoleErrors.slice(0, 12).forEach((e) => console.log('  ', e.slice(0, 220)));
console.log('== NET:', netErrors.length);
netErrors.slice(0, 12).forEach((e) => console.log('  ', e));
await shot(page, 'dbg_room');
await browser.close();

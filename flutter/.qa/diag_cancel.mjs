import { launch, boot, shot, clickByText, clickContaining, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page, consoleErrors, netErrors } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);

await clickContaining(page, 'Live', { timeout: 12000 });
await page.waitForTimeout(2500);
try {
  await clickContaining(page, 'Enter Room', { timeout: 12000 });
} catch {
  await clickContaining(page, 'Mindful Mornings', { timeout: 12000 });
}
await page.waitForTimeout(4000);

// Click smallest "Request to speak"
const findNode = (re) => page.evaluate((reStr) => {
  const els = [...document.querySelectorAll('flt-semantics')];
  let best = null, bestArea = Infinity;
  for (const el of els) {
    const t = el.getAttribute('aria-label') || (el.innerText || '').trim();
    if (!new RegExp(reStr, 'i').test(t)) continue;
    const r = el.getBoundingClientRect();
    if (r.width < 10 || r.height < 10) continue;
    const area = r.width * r.height;
    if (area < bestArea) { best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = area; }
  }
  return best;
}, re.source);

const rh = await findNode(/request to speak/);
console.log('request-to-speak node:', JSON.stringify(rh));
if (rh) {
  await page.mouse.click(rh.x, rh.y);
  await page.waitForTimeout(3000);
}
const pendingNode = await findNode(/cancel stage request/);
console.log('pending node:', JSON.stringify(pendingNode));
if (pendingNode) {
  await page.mouse.click(pendingNode.x, pendingNode.y);
  await page.waitForTimeout(3500);
}
const backNode = await findNode(/request to speak/);
console.log('after cancel, request-to-speak node:', JSON.stringify(backNode));
await shot(page, 'diag_cancel_after');
console.log('\nTEXT:', (await pageText(page)).slice(0, 200));
console.log('\nCONSOLE:', consoleErrors.slice(0, 10));
console.log('\nNET:', netErrors.slice(0, 8));
await page.close();

import { launch, boot, clickByText, clickContaining, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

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

// Click Request to speak
const rh = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) =>
    /request to speak|stage request/i.test(e.getAttribute('aria-label') || (e.innerText || '').trim())
  );
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (el.innerText || '').trim(), aria: el.getAttribute('aria-label') };
});
console.log('RAISE HAND NODE:', JSON.stringify(rh));
if (rh) {
  await page.mouse.click(rh.x, rh.y);
  await page.waitForTimeout(3500);
  const tree = await dumpTree(page, 300);
  console.log('AFTER CLICK:');
  for (const l of tree) {
    if (/speak|stage|heart|gift|pending|cancel/i.test(l)) console.log(' ', l);
  }
  console.log('\nTEXT:', (await pageText(page)).slice(0, 300));
}
console.log('\nCONSOLE:', consoleErrors.slice(0, 8));
console.log('\nNET:', netErrors.slice(0, 8));
await page.close();

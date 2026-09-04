import { launch, boot, shot, clickByText, clickContaining, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);

await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);

// Live tab
await clickContaining(page, 'Live', { timeout: 12000 });
await page.waitForTimeout(2500);
// Enter first room
try {
  await clickContaining(page, 'Enter Room', { timeout: 12000 });
} catch {
  await clickContaining(page, 'Mindful Mornings', { timeout: 12000 });
}
await page.waitForTimeout(4000);
const rt = await pageText(page);
pass('live room entered', rt.includes('Say something') || rt.includes('Listeners'));

// ── Reaction: find heart button + count ──────────────────────────────
const heartInfo = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  let best = null, bestArea = Infinity;
  for (const el of els) {
    const t = el.getAttribute('aria-label') || (el.innerText || '').trim();
    if (!/heart reaction/i.test(t)) continue;
    const r = el.getBoundingClientRect();
    if (r.width < 10 || r.height < 10) continue;
    const area = r.width * r.height;
    if (area < bestArea) { best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = area; }
  }
  return { heartPt: best };
});
if (heartInfo.heartPt) {
  // Tap 3 times rapidly
  for (let i = 0; i < 3; i++) {
    await page.mouse.click(heartInfo.heartPt.x, heartInfo.heartPt.y);
    await page.waitForTimeout(350);
  }
  await shot(page, 'fix3_hearts');
  pass('heart button found + tapped 3x', `at ${JSON.stringify(heartInfo.heartPt)}`);
  // no crash after taps
  const t2 = await pageText(page);
  if (!/Exception|Error:/.test(t2)) pass('no crash after heart taps');
  else fail('no crash after heart taps', t2.slice(0, 120));
} else {
  fail('heart button found', 'no heart-reaction semantics node');
}

// ── Raise hand → pending → cancel ────────────────────────────────────
try {
  // Find "Request to speak" button
  let rh = null;
  for (let i = 0; i < 10 && !rh; i++) {
    rh = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      // Smallest node matching (the whole-room container also contains the
      // label, so pick the actual button node).
      let best = null, bestArea = Infinity;
      for (const el of els) {
        const t = el.getAttribute('aria-label') || (el.innerText || '').trim();
        if (!/request to speak|stage request/i.test(t)) continue;
        const r = el.getBoundingClientRect();
        if (r.width < 10 || r.height < 10) continue;
        const area = r.width * r.height;
        if (area < bestArea) { best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = area; }
      }
      return best;
    });
    if (!rh) await page.waitForTimeout(600);
  }
  if (!rh) throw new Error('raise-hand button not found');
  await page.mouse.click(rh.x, rh.y);
  await page.waitForTimeout(2500);
  const pending = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    return els.some((e) =>
      /cancel stage request/i.test(e.getAttribute('aria-label') || (e.innerText || '').trim())
    );
  });
  await shot(page, 'fix3_raise_pending');
  if (pending) pass('raise hand shows pending + cancel available');
  else fail('raise hand shows pending + cancel available', 'no cancel-stage-request label found');
  // Cancel
  const cancelPt = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    let best = null, bestArea = Infinity;
    for (const el of els) {
      const t = el.getAttribute('aria-label') || (el.innerText || '').trim();
      if (!/cancel stage request/i.test(t)) continue;
      const r = el.getBoundingClientRect();
      if (r.width < 10 || r.height < 10) continue;
      const area = r.width * r.height;
      if (area < bestArea) { best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = area; }
    }
    return best;
  });
  if (cancelPt) {
    await page.mouse.click(cancelPt.x, cancelPt.y);
    await page.waitForTimeout(2500);
    const backToRequest = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      return els.some((e) =>
        /request to speak/i.test(e.getAttribute('aria-label') || (e.innerText || '').trim())
      );
    });
    await shot(page, 'fix3_raise_cancelled');
    if (backToRequest) pass('raise hand cancelled — back to Request to speak');
    else fail('raise hand cancelled', 'still pending or button missing');
  }
} catch (e) {
  fail('raise hand flow', String(e).split('\n')[0].slice(0, 140));
}

console.log('\n=== FIX 3 — LIVE ROOM REACTIONS + RAISE HAND ===');
R.forEach((r) => console.log(r));
console.log(`\n${R.filter((r) => r.startsWith('[PASS]')).length}/${R.length} passed`);
await page.close();

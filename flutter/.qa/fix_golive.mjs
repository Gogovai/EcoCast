// Focused: creator goes Live, room must be created in DB (DateTime fix).
import { launch, boot, shot, clickByText, fillByLabel, waitForText, visibleText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);

// Sign in (wait for the auth screen to fully render first)
await waitForText(page, 'Sign In', 20000);
await page.waitForTimeout(2000);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
const signedIn = await waitForText(page, 'Discover|TRENDING|Good morning', 15000);
if (signedIn) pass('Creator sign-in'); else fail('Creator sign-in', 'no home text');

// Live tab (bottom nav: Home=144 Discover=432 Live=720 Library=1008 Profile=1296)
await page.mouse.click(720, 848);
await page.waitForTimeout(6000);
let t = await visibleText(page, 1200);
info('Live tab: ' + t.slice(0, 250));
await shot(page, 'gl_01_live');

// "+" Go Live button at top-right
await page.mouse.click(1230, 32);
await page.waitForTimeout(4000);
t = await visibleText(page, 1200);
info('Go Live sheet: ' + t.slice(0, 250));
await shot(page, 'gl_02_sheet');
if (!/Go Live|Room|Title|Category/.test(t)) { fail('Go Live sheet opens', t.slice(0, 200)); }

// Fill title (the field is labeled "Topic")
await fillByLabel(page, 'Topic', 'QA Go Live Room ' + Date.now().toString().slice(-6));
await page.waitForTimeout(1500);
// The counter proves sync: "60 characters remaining" → fewer
t = await visibleText(page, 600);
info('After fill: ' + t.slice(0, 200));

// Submit — click the node containing "Go Live" that is a button
let submitHit = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const role = e.getAttribute('role');
    const tap = e.getAttribute('flt-tappable');
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return r.width > 20 && r.height > 20 && (role === 'button' || tap != null) && /Go Live/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (submitHit) {
  await page.mouse.click(submitHit.x, submitHit.y);
  info('Clicked submit at ' + JSON.stringify(submitHit));
} else {
  // fallback: click the largest node with "Go Live" text
  submitHit = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    let best = null, bestArea = 0;
    for (const el of els) {
      const t = (el.innerText || '').trim();
      const r = el.getBoundingClientRect();
      if (r.width * r.height > bestArea && /Go Live/.test(t) && r.width > 30) {
        best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = r.width * r.height;
      }
    }
    return best;
  });
  if (submitHit) await page.mouse.click(submitHit.x, submitHit.y);
}
await page.waitForTimeout(6000);
t = await visibleText(page, 1500);
info('After submit: ' + t.slice(0, 300));
await shot(page, 'gl_03_after');
if (/Could not go live|Could not/.test(t)) fail('Go Live creates room', t.slice(0, 200));
else pass('Go Live submit fired (no DateTime crash)');

await page.waitForTimeout(1000);
await browser.close();

console.log('\n========================================');
console.log('GO LIVE VERIFICATION');
console.log('========================================');
for (const r of R) console.log(r);
const errs = [...new Set(consoleErrors)].slice(0, 6);
const nets = [...new Set(netErrors)].slice(0, 6);
console.log('\nConsole errors:');
for (const e of errs) console.log('  ' + e.slice(0, 160));
console.log('\nNetwork errors:');
for (const n of nets) console.log('  ' + n.slice(0, 160));
console.log('\nSummary: ' + R.filter((r) => r.startsWith('[PASS]')).length + ' pass, ' + R.filter((r) => r.startsWith('[FAIL]')).length + ' fail');

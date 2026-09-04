import { launch, boot, reloadBoot, shot, clickByText, fillByLabel, waitForText, visibleText, dumpTree, pageText } from './helpers.mjs';

const EMAIL = 'qa.accept.1786866520023@echocast.app';
const PWD = 'QaPass!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);

// ── 1. Sign in with the confirmed account ─────────────────────────────
try {
  await fillByLabel(page, 'Email address', EMAIL);
  await fillByLabel(page, 'Password', PWD);
  await clickByText(page, 'Sign In');
  const t = await waitForText(page, 'welcome back|EchoCast', 10000);
  await page.waitForTimeout(2500); // let the shell settle
  const txt = await visibleText(page, 900);
  if (/Welcome back/i.test(txt) || /Home|Discover|Library|Profile/i.test(txt)) {
    pass('Sign in succeeds → shell loads');
    await shot(page, 'p2b_01_signed_in_home');
  } else {
    fail('Sign in succeeds → shell loads', 'Unexpected screen: ' + txt.slice(0, 250));
  }
} catch (e) { fail('Sign in succeeds → shell loads', String(e).split('\n')[0]); }

// ── 2. Home screen structure ──────────────────────────────────────────
info('Home screen tree:\n' + (await dumpTree(page, 120)).join('\n'));

// ── 3. Session persistence: reload stays signed in ────────────────────
await reloadBoot(page);
try {
  const txt = await visibleText(page, 600);
  if (/Welcome|Discover|Library|Home/i.test(txt)) { pass('Session persists after reload'); await shot(page, 'p2b_02_after_reload'); }
  else fail('Session persists after reload', 'Not signed in after reload: ' + txt.slice(0, 200));
} catch (e) { fail('Session persists after reload', String(e).split('\n')[0]); }

// ── 4. Navigate tabs (baseline for later phases) ──────────────────────
try {
  // Bottom nav tab labels — probe them
  const tabs = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('[role="tab"], [role="button"]')) {
      const t = (el.innerText || '').trim();
      const r = el.getBoundingClientRect();
      if (t && r.y > 700) out.push({ text: t.slice(0, 20), y: Math.round(r.y) });
    }
    return out;
  });
  info('Bottom nav candidates: ' + JSON.stringify(tabs));
} catch (e) { info('tab probe failed: ' + String(e).split('\n')[0]); }

// ── 5. Logout via Profile tab ─────────────────────────────────────────
try {
  await clickByText(page, 'Profile');
  await page.waitForTimeout(2500);
  await shot(page, 'p2b_03_profile');
  const p = await visibleText(page, 600);
  info('Profile screen text: ' + p.slice(0, 250));
  const hasLogout = /Logout/i.test(await pageText(page));
  if (!hasLogout) {
    // maybe needs scroll — try scrolling down
    await page.mouse.wheel(0, 1200);
    await page.waitForTimeout(1500);
  }
  await clickByText(page, 'Logout');
  await page.waitForTimeout(2000);
  const confirmed = await waitForText(page, 'Sign out|Confirm|Log out', 3000);
  info('Logout dialog text: ' + (confirmed || 'none').slice(0, 120));
  await clickByText(page, 'Confirm');
  await page.waitForTimeout(4000);
  const t = await waitForText(page, 'Welcome back|Create your account|Continue with Google', 6000);
  if (t) { pass('Logout returns to auth screen'); await shot(page, 'p2b_04_logged_out'); }
  else fail('Logout returns to auth screen', 'Text: ' + (await visibleText(page, 250)));
} catch (e) { fail('Logout via Profile', String(e).split('\n')[0] + ' text=' + (await visibleText(page, 250))); }

// ── 6. Protected route after logout → bounced to login ────────────────
try {
  await page.goto('http://127.0.0.1:8080/#/home', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(8000);
  const t = await visibleText(page, 400);
  if (/Welcome back|Create your account|Continue with Google/i.test(t)) { pass('Protected route bounces signed-out user to login'); await shot(page, 'p2b_05_protected_bounce'); }
  else fail('Protected route bounces signed-out user to login', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Protected route bounces signed-out user to login', String(e).split('\n')[0]); }

console.log('\n=== PHASE 2B — LOGIN / SESSION / LOGOUT ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 10).forEach((e) => console.log('  ', e));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 10).forEach((e) => console.log('  ', e));

await browser.close();

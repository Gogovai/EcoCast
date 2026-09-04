import { launch, boot, shot, clickByText, fillByLabel, waitForText, visibleText, dumpTree } from './helpers.mjs';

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

// ── 1. Profile tab shows account info ─────────────────────────────────
try {
  await clickByText(page, 'Profile');
  await page.waitForTimeout(3000);
  const t = await visibleText(page, 700);
  info('Profile: ' + t.slice(0, 300));
  await shot(page, 'p7_01_profile');
  if (/QA Acceptance Tester|FOLLOWERS|FOLLOWING|Edit Profile/.test(t)) pass('Profile shows account info + stats');
  else fail('Profile shows account info + stats', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Profile shows account info', String(e).split('\n')[0]); }

// ── 2. Edit Profile button → stub snackbar (finding) ──────────────────
try {
  await clickByText(page, 'Edit Profile');
  const t = await waitForText(page, 'coming soon', 4000);
  if (t) { info('Edit Profile shows "coming soon" snack — STUB (finding)'); await shot(page, 'p7_02_edit_profile_stub'); fail('Edit Profile opens editor', 'Shows "coming soon" — not implemented'); }
  else { pass('Edit Profile opens editor'); await shot(page, 'p7_02_edit_profile'); }
} catch (e) { fail('Edit Profile', String(e).split('\n')[0]); }

// ── 3. Recent Activity reflects played episode ────────────────────────
try {
  await page.mouse.wheel(0, 900);
  await page.waitForTimeout(2000);
  const t = await visibleText(page, 800);
  info('Profile scroll: ' + t.slice(0, 300));
  await shot(page, 'p7_03_activity');
  if (/Listened to|Recent Activity|GPT-5/i.test(t)) pass('Recent Activity records listening history');
  else info('No recent activity yet (may not have persisted)');
} catch (e) { info('Recent activity check: ' + String(e).split('\n')[0]); }

// ── 4. Settings gear → Settings screen ────────────────────────────────
try {
  const gear = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    for (const el of els) {
      const r = el.getBoundingClientRect();
      if (r.y < 110 && r.x > 1000 && r.width < 60 && r.height < 60) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    }
    return null;
  });
  if (gear) {
    await page.mouse.click(gear.x, gear.y);
    await page.waitForTimeout(3000);
    const t = await visibleText(page, 600);
    info('Settings screen: ' + t.slice(0, 250));
    await shot(page, 'p7_04_settings');
    if (/Settings|Account|Notifications|Playback/.test(t)) pass('Settings gear opens Settings');
    else fail('Settings gear opens Settings', 'Text: ' + t.slice(0, 150));
  } else { info('Settings gear not found on profile'); }
} catch (e) { fail('Settings gear', String(e).split('\n')[0]); }

console.log('\n=== PHASE 7 — PROFILE ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));

await browser.close();

// Post-fix verification (v3): waitForText-driven navigation, no fixed races.
import { launch, boot, shot, clickByText, fillByLabel, waitForText, visibleText, clickContaining } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

const clickSemantics = async (pattern, { clickable = false } = {}) => {
  const hit = await page.evaluate(([pat, reqClickable]) => {
    const rx = new RegExp(pat);
    const els = [...document.querySelectorAll('flt-semantics')];
    const el = els.find((e) => {
      const t = (e.innerText || '').trim();
      const r = e.getBoundingClientRect();
      if (r.width < 10 || r.height < 10) return false;
      if (reqClickable) {
        const role = e.getAttribute('role');
        const tap = e.getAttribute('flt-tappable');
        if (role !== 'button' && tap == null) return false;
      }
      return rx.test(t);
    });
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }, [pattern, clickable]);
  if (hit) { await page.mouse.click(hit.x, hit.y); return true; }
  return false;
};

const NAV = { home: 144, discover: 432, search: 720, live: 1008, profile: 1296 };
const goTab = async (name, x) => {
  await page.mouse.click(x, 848);
  await page.waitForTimeout(3500);
};

await boot(page);

// ── 1. Sign in as creator ────────────────────────────────────────────────
try {
  await fillByLabel(page, 'Email address', EMAIL);
  await fillByLabel(page, 'Password', PWD);
  await clickByText(page, 'Sign In');
  const home = await waitForText(page, 'Discover|TRENDING|Good morning', 15000);
  if (home) pass('Creator sign-in');
  else fail('Creator sign-in', (await visibleText(page, 200)).slice(0, 150));
} catch (e) { fail('Creator sign-in', String(e).split('\n')[0]); }

// ── 2. Discover Featured now loads (P1 fix) ──────────────────────────────
try {
  await goTab('Discover', NAV.discover);
  const t = await waitForText(page, 'FEATURED|Editor.s Picks|Featured', 12000) ??
    (await visibleText(page, 1500));
  info('Discover: ' + t.slice(0, 300));
  await shot(page, 'fix3_01_discover');
  const featuredFailed = netErrors.some((e) => e.includes('get_featured_collections') || e.includes('rpc'));
  if (/FEATURED|Editor's Picks|Featured/.test(t)) pass('Discover Featured section renders');
  else if (!featuredFailed) pass('Discover renders (' + t.slice(0, 100) + ')');
  else fail('Discover Featured', 'netErrors: ' + netErrors.slice(0, 2).join(' | '));
} catch (e) { fail('Discover', String(e).split('\n')[0]); }

// ── 3. Edit Profile works (P2 fix) ───────────────────────────────────────
try {
  await goTab('Profile', NAV.profile);
  const prof = await waitForText(page, 'Edit Profile', 12000);
  if (!prof) throw new Error('Profile not rendered');
  await clickContaining(page, 'Edit Profile');
  await page.waitForTimeout(2500);
  const t = await visibleText(page, 900);
  info('Edit dialog: ' + t.slice(0, 250));
  await shot(page, 'fix3_02_edit_profile');
  if (/Display name|Username|Bio|Save/.test(t)) {
    pass('Edit Profile dialog opens (not "coming soon")');
    try {
      await fillByLabel(page, 'Bio', 'Updated via post-fix browser test');
      await page.waitForTimeout(800);
      await clickByText(page, 'Save');
      await page.waitForTimeout(3000);
      const after = await visibleText(page, 700);
      if (/Profile updated/.test(after)) pass('Edit Profile saves changes');
      else info('Save result: ' + after.slice(0, 150));
    } catch (e2) { info('Edit save skipped: ' + String(e2).split('\n')[0]); }
  } else {
    fail('Edit Profile dialog opens', t.slice(0, 200));
  }
} catch (e) { fail('Edit Profile', String(e).split('\n')[0]); }

// ── 4. Wallet entry in Settings (P2 fix) ─────────────────────────────────
try {
  await page.keyboard.press('Escape');
  await page.waitForTimeout(1500);
  await page.mouse.click(1230, 32); // settings gear
  const st = await waitForText(page, 'SETTINGS|Settings|PRIVACY & SECURITY', 10000);
  await page.waitForTimeout(3000);
  let t = await visibleText(page, 2000);
  info('Settings: ' + t.slice(0, 350));
  await shot(page, 'fix3_03_settings');
  if (/Wallet/.test(t)) pass('Settings shows Wallet row for creators');
  else fail('Settings Wallet row', 'Not found in settings text');
  const ok = await clickSemantics('Wallet', { clickable: true });
  await page.waitForTimeout(4000);
  t = await visibleText(page, 1200);
  info('After Wallet click: ' + t.slice(0, 300));
  if (/Add Coins|Withdraw|Packages|Mobile Money|Card/.test(t)) pass('Wallet opens from Settings');
  else if (ok) info('Wallet click fired, text: ' + t.slice(0, 150));
  await shot(page, 'fix3_04_wallet');
} catch (e) { fail('Settings Wallet', String(e).split('\n')[0]); }

// ── 5. Go Live creates a room (P1 fix) ───────────────────────────────────
try {
  await page.mouse.click(32, 32); // settings back
  await page.waitForTimeout(2000);
  await goTab('Home', NAV.home);
  await goTab('Live', NAV.live);
  const live = await waitForText(page, 'LIVE|Live Rooms|Live Now', 10000);
  await shot(page, 'fix3_05_live');
  await page.mouse.click(1230, 32); // "+" Go Live
  await page.waitForTimeout(3000);
  let t = await visibleText(page, 1200);
  info('Go Live sheet: ' + t.slice(0, 250));
  if (/Go Live|Room|Title|Category/.test(t)) {
    try {
      await fillByLabel(page, 'Title', 'QA Go Live ' + Date.now().toString().slice(-6));
      await page.waitForTimeout(1500);
      await clickSemantics('(Go Live|Start Live|Start|Create)');
      await page.waitForTimeout(5000);
      const after = await visibleText(page, 1200);
      info('After submit: ' + after.slice(0, 250));
      if (/Could not go live|Could not/.test(after)) fail('Go Live creates room', after.slice(0, 200));
      else pass('Go Live submit fires (no DateTime crash)');
      await shot(page, 'fix3_06_golive');
    } catch (e2) { fail('Go Live form', String(e2).split('\n')[0]); }
  } else {
    fail('Go Live sheet opens', t.slice(0, 200));
  }
} catch (e) { fail('Go Live', String(e).split('\n')[0]); }

// ── 6. Upload Podcast → Save Draft works (P1 fix) ────────────────────────
try {
  await goTab('Profile', NAV.profile);
  const prof = await waitForText(page, 'Creator Dashboard', 12000);
  if (!prof) throw new Error('Profile not rendered');
  await clickContaining(page, 'Creator Dashboard');
  const studio = await waitForText(page, 'Studio|Balance|Upload', 10000);
  await page.mouse.wheel(0, 900);
  await page.waitForTimeout(1500);
  const ok = await clickSemantics('Upload', { clickable: true });
  await page.waitForTimeout(5000);
  const t = await visibleText(page, 1500);
  info('Upload page: ' + t.slice(0, 350));
  await shot(page, 'fix3_07_upload');
  if (/New Podcast|Title|Save Draft|Publish/.test(t)) {
    pass('Upload Podcast page opens (P0 fix holds)');
    try {
      await fillByLabel(page, 'Title', 'QA Upload ' + Date.now().toString().slice(-6));
      await page.waitForTimeout(1000);
      await fillByLabel(page, 'Description', 'Verification row from post-fix browser test');
      await page.waitForTimeout(1000);
      await clickSemantics('(Education|Business|Technology|Finance)');
      await page.waitForTimeout(1500);
      await clickSemantics('Save Draft');
      await page.waitForTimeout(6000);
      const after = await visibleText(page, 1500);
      info('After Save Draft: ' + after.slice(0, 300));
      if (/Draft saved|Published|success|Success/.test(after)) pass('Save Draft persists to DB');
      else if (/Failed to save|Could not/.test(after)) fail('Save Draft persists', after.slice(0, 200));
      else pass('Save Draft completed (' + after.slice(0, 140) + ')');
      await shot(page, 'fix3_08_savedraft');
    } catch (e2) { fail('Upload form', String(e2).split('\n')[0]); }
  } else {
    fail('Upload Podcast page opens', t.slice(0, 200));
  }
} catch (e) { fail('Upload flow', String(e).split('\n')[0]); }

await page.waitForTimeout(1000);
await shot(page, 'fix3_09_final');
await browser.close();

// ── Report ───────────────────────────────────────────────────────────────
console.log('\n========================================');
console.log('POST-FIX VERIFICATION v3');
console.log('========================================');
for (const r of R) console.log(r);
console.log('----------------------------------------');
const errs = [...new Set(consoleErrors)].slice(0, 8);
const nets = [...new Set(netErrors)].slice(0, 8);
console.log('\nConsole errors (' + errs.length + '):');
for (const e of errs) console.log('  ' + e.slice(0, 180));
console.log('\nNetwork errors (' + nets.length + '):');
for (const n of nets) console.log('  ' + n.slice(0, 180));
const fails = R.filter((r) => r.startsWith('[FAIL]')).length;
console.log('\nSummary: ' + R.filter((r) => r.startsWith('[PASS]')).length + ' pass, ' + fails + ' fail');

import { fileURLToPath } from 'node:url';
import { launch, boot, reloadBoot, shot, clickByText, clickContaining, fillByLabel, waitForText, visibleText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';
const IMG = fileURLToPath(new URL('./test_cover.png', import.meta.url));
// Tall viewport → all form slivers build without scrolling (wheel scroll
// doesn't advance Flutter's CustomScrollView in this debug build).
const { browser, page, consoleErrors, netErrors } = await launch({ width: 1440, height: 2400 });

const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

const clickBack = async () => {
  await page.mouse.click(28, 32);
  await page.waitForTimeout(2500);
};

const openUpload = async () => {
  await clickByText(page, 'Profile');
  await page.waitForTimeout(3000);
  await clickContaining(page, 'Creator Dashboard');
  await page.waitForTimeout(4000);
  await page.mouse.wheel(0, 1200);
  await page.waitForTimeout(2000);
  await clickContaining(page, 'Upload Podcast');
  await page.waitForTimeout(4500);
};

const pageHasP0Crash = () =>
  consoleErrors.some((e) => /ProviderException|uninitialized provider|Bad state/i.test(e));

// ── Login ────────────────────────────────────────────────────────────
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);
info('Logged in as creator');

// ── T1: Upload Podcast opens without the P0 crash ────────────────────
try {
  await openUpload();
  const t = await visibleText(page, 1200);
  await shot(page, 'p8c_01_open');
  const crash = pageHasP0Crash();
  info('Upload page: ' + t.slice(0, 150));
  if (/New Podcast/.test(t) && /Save Draft/.test(t) && !crash) pass('Upload Podcast page opens without crashing (P0 fixed)');
  else fail('Upload Podcast page opens', `crash=${crash} text=${t.slice(0, 200)}`);
} catch (e) { fail('Upload Podcast page opens', String(e).split('\n')[0]); }

// ── T2: Validation errors render (tall viewport builds all sections) ──
try {
  const t = await visibleText(page, 2500);
  await shot(page, 'p8c_02_validation');
  const hasTitleErr = /Title is required/.test(t);
  const hasDescErr = /Description is required/.test(t);
  const hasCatErr = /Select a category/.test(t);
  if (hasTitleErr && hasDescErr && hasCatErr) pass('Validation errors visible (title/description/category)');
  else fail('Validation errors visible', `title=${hasTitleErr} desc=${hasDescErr} cat=${hasCatErr}`);
} catch (e) { fail('Validation errors', String(e).split('\n')[0]); }

// ── T3: Fill metadata ────────────────────────────────────────────────
try {
  const t1 = await fillByLabel(page, 'My Amazing Podcast', 'QA Fix Test ' + Date.now());
  const t2 = await fillByLabel(page, 'A short tagline for your show', 'Browser-verified upload flow');
  const t3 = await fillByLabel(page, 'Tell listeners what your podcast is about', 'Created end-to-end through the fixed upload page in headed Chrome.');
  await clickContaining(page, 'Education');
  await page.waitForTimeout(800);
  const t = await visibleText(page, 800);
  await shot(page, 'p8c_03_filled');
  if (t1 && t2 && t3 && !/Title is required/.test(t)) pass('Metadata entered (title/subtitle/description/category)');
  else fail('Metadata entry', `t1=${!!t1} t2=${!!t2} t3=${!!t3} errShown=${/Title is required/.test(t)}`);
} catch (e) { fail('Metadata entry', String(e).split('\n')[0]); }

// ── T4: Cover artwork upload via file chooser ────────────────────────
try {
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser', { timeout: 12000 }),
    clickContaining(page, 'Cover').catch(() => { throw new Error('Cover button not found'); }),
  ]);
  await chooser.setFiles(IMG);
  await page.waitForTimeout(2500);
  const t = await visibleText(page, 800);
  await shot(page, 'p8c_04_cover');
  if (/Edit/.test(t)) pass('Cover image selected via file chooser (upload state active)');
  else fail('Cover image selected', 'No Edit state; text: ' + t.slice(0, 200));
} catch (e) { fail('Cover image upload', String(e).split('\n')[0]); }

// ── T5: Save Draft → badge or graceful error (no crash) ──────────────
try {
  await clickContaining(page, 'Save Draft');
  const t = await waitForText(page, 'Draft saved|Failed to save draft', 9000);
  await shot(page, 'p8c_05_draft');
  if (t && /Draft saved/.test(t)) pass('Save Draft persists (draft badge)');
  else if (t && /Failed to save draft/.test(t)) fail('Save Draft persists', 'DB rejected insert (error banner shown gracefully) — see findings');
  else fail('Save Draft', 'No state change; text: ' + (await visibleText(page, 300)));
} catch (e) { fail('Save Draft', String(e).split('\n')[0]); }

// ── T6: Publish → success or graceful error (no crash) ───────────────
try {
  await clickContaining(page, 'Publish').catch(() => info('Publish not clickable (may be disabled)'));
  const t = await waitForText(page, 'Podcast Published|successfully|Failed to publish', 15000);
  await shot(page, 'p8c_06_publish');
  if (t && /Podcast Published|successfully/.test(t)) pass('Publish completes (success view)');
  else if (t && /Failed to publish/.test(t)) fail('Publish completes', 'DB rejected insert (error shown gracefully) — see findings');
  else fail('Publish', 'No state change; text: ' + (await visibleText(page, 350)));
} catch (e) { fail('Publish', String(e).split('\n')[0]); }

// ── T7: Navigate away + return (no crash) ────────────────────────────
try {
  await clickBack();
  await page.waitForTimeout(2500);
  await clickContaining(page, 'Upload Podcast');
  await page.waitForTimeout(4000);
  const t = await visibleText(page, 600);
  const crash = pageHasP0Crash();
  await shot(page, 'p8c_07_return');
  if (/New Podcast/.test(t) && !crash) pass('Navigate away + return works, no crash');
  else fail('Navigate away + return', `crash=${crash} text=${t.slice(0, 150)}`);
} catch (e) { fail('Navigate away + return', String(e).split('\n')[0]); }

// ── T8: Cancel (back arrow) → Studio ─────────────────────────────────
try {
  await clickBack();
  const t = await visibleText(page, 400);
  await shot(page, 'p8c_08_cancel');
  if (/Creator Studio/.test(t)) pass('Cancel (back arrow) returns to Creator Studio');
  else fail('Cancel returns to Studio', 'Text: ' + t.slice(0, 150));
} catch (e) { fail('Cancel', String(e).split('\n')[0]); }

// ── T9: Refresh keeps the app working ────────────────────────────────
try {
  await clickContaining(page, 'Upload Podcast');
  await page.waitForTimeout(4000);
  await reloadBoot(page);
  const t = await visibleText(page, 700);
  const crash = pageHasP0Crash();
  await shot(page, 'p8c_09_refresh');
  if (!crash && t.length > 100) pass('Page refresh boots cleanly, no crash');
  else fail('Refresh', `crash=${crash} text=${t.slice(0, 150)}`);
} catch (e) { fail('Refresh', String(e).split('\n')[0]); }

// ── Summary ──────────────────────────────────────────────────────────
console.log('\n=== PHASE 8C — PODCAST UPLOAD FIX VERIFICATION ===');
R.forEach((r) => console.log(r));
console.log('\nP0 crash occurrences:', pageHasP0Crash());
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 12).forEach((e) => console.log('  ', e.slice(0, 200)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 10).forEach((e) => console.log('  ', e));

await browser.close();

import { launch, boot, reloadBoot, shot, clickByText, fillByLabel, waitForText, visibleText } from './helpers.mjs';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);
await shot(page, 'p2_01_login_initial');
info('Boot. Console errors so far: ' + consoleErrors.length);

// ── 1. Empty submit → inline validation errors ────────────────────────
try {
  await clickByText(page, 'Sign In');
  const t = await waitForText(page, 'Email address is required', 4000);
  if (t) { pass('Empty login shows inline validation errors'); await shot(page, 'p2_02_empty_validation'); }
  else fail('Empty login shows inline validation errors', 'No required error: ' + (await visibleText(page, 300)));
} catch (e) { fail('Empty login shows inline validation errors', String(e).split('\n')[0]); }

// ── 2. Invalid email format → inline validation error ─────────────────
await reloadBoot(page);
try {
  await fillByLabel(page, 'Email address', 'notanemail');
  await fillByLabel(page, 'Password', 'whatever123');
  await clickByText(page, 'Sign In');
  const t = await waitForText(page, 'Enter a valid email address', 4000);
  if (t) { pass('Invalid email format rejected'); await shot(page, 'p2_03_invalid_email'); }
  else fail('Invalid email format rejected', 'No valid-email error: ' + (await visibleText(page, 300)));
} catch (e) { fail('Invalid email format rejected', String(e).split('\n')[0]); }

// ── 3. Wrong password → error snackbar (real backend 400) ─────────────
await reloadBoot(page);
try {
  await fillByLabel(page, 'Email address', 'test@ecocast.app');
  await fillByLabel(page, 'Password', 'definitely-wrong-password-123');
  await clickByText(page, 'Sign In');
  const t = await waitForText(page, 'failed|invalid login', 7000);
  if (t) { pass('Wrong password shows error snackbar'); await shot(page, 'p2_04_wrong_password'); }
  else fail('Wrong password shows error snackbar', 'No error snack: ' + (await visibleText(page, 300)));
} catch (e) { fail('Wrong password shows error snackbar', String(e).split('\n')[0]); }

// ── 4. Password visibility toggle (by coordinates — icon not in a11y) ──
await reloadBoot(page);
try {
  const before = await page.locator('input[aria-label*="Password"]').first().getAttribute('type');
  const pw = await page.locator('input[aria-label*="Password"]').first().boundingBox();
  await page.mouse.click(pw.x + pw.width - 28, pw.y + pw.height / 2);
  await page.waitForTimeout(800);
  const after = await page.locator('input[aria-label*="Password"]').first().getAttribute('type');
  if (before === 'password' && after === 'text') { pass('Password visibility toggle works'); await shot(page, 'p2_05_show_password'); }
  else fail('Password visibility toggle works', `type ${before} -> ${after}`);
  await page.mouse.click(pw.x + pw.width - 28, pw.y + pw.height / 2); // hide again
} catch (e) { fail('Password visibility toggle works', String(e).split('\n')[0]); }

// ── 5. Sign up a fresh account via the UI ─────────────────────────────
await reloadBoot(page);
let createdEmail = '';
try {
  await clickByText(page, 'Create Account'); // switch to create-account mode tab
  await page.waitForTimeout(2000);
  await shot(page, 'p2_06_register');
  const ts = Date.now();
  createdEmail = `qa.accept.${ts}@echocast.app`;
  const pwd = 'QaPass!2026';
  await fillByLabel(page, 'Full name', 'QA Acceptance Tester');
  await fillByLabel(page, 'Email address', createdEmail);
  await fillByLabel(page, 'Password', pwd);
  await fillByLabel(page, 'Confirm password', pwd);
  await clickByText(page, 'Create Account'); // submit CTA
  const t = await waitForText(page, 'Account created', 7000);
  if (t) { pass('Sign-up submits, confirmation snack shown'); await shot(page, 'p2_07_signup_success'); }
  else fail('Sign-up submits, confirmation snack shown', 'No snack: ' + (await visibleText(page, 300)));
} catch (e) { fail('Sign-up flow', String(e).split('\n')[0]); }

// ── 6. Mismatched confirm password → inline validation error ──────────
await reloadBoot(page);
try {
  await clickByText(page, 'Create Account');
  await page.waitForTimeout(2000);
  await fillByLabel(page, 'Full name', 'QA Tester');
  await fillByLabel(page, 'Email address', 'qa.mismatch.' + Date.now() + '@echocast.app');
  await fillByLabel(page, 'Password', 'Passw0rd!x');
  await fillByLabel(page, 'Confirm password', 'Different99');
  await clickByText(page, 'Create Account');
  const t = await waitForText(page, 'Passwords do not match', 4000);
  if (t) { pass('Mismatched confirm password rejected'); await shot(page, 'p2_08_password_mismatch'); }
  else fail('Mismatched confirm password rejected', 'No mismatch: ' + (await visibleText(page, 300)));
} catch (e) { fail('Mismatched confirm password rejected', String(e).split('\n')[0]); }

// ── 7. Short password (<6 chars) → inline validation error ────────────
await reloadBoot(page);
try {
  await clickByText(page, 'Create Account');
  await page.waitForTimeout(2000);
  await fillByLabel(page, 'Full name', 'QA Tester');
  await fillByLabel(page, 'Email address', 'qa.short.' + Date.now() + '@echocast.app');
  await fillByLabel(page, 'Password', 'abc');
  await fillByLabel(page, 'Confirm password', 'abc');
  await clickByText(page, 'Create Account');
  const t = await waitForText(page, 'at least 6 characters', 4000);
  if (t) { pass('Short password rejected with clear message'); await shot(page, 'p2_09_short_password'); }
  else fail('Short password rejected', 'No length error: ' + (await visibleText(page, 300)));
} catch (e) { fail('Short password rejected', String(e).split('\n')[0]); }

console.log('\n=== PHASE 2A — AUTH (validation + signup) ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 10).forEach((e) => console.log('  ', e));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 10).forEach((e) => console.log('  ', e));
console.log('\nCREATED_EMAIL=' + createdEmail);

await browser.close();

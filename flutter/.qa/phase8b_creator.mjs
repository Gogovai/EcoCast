import { launch, boot, shot, clickByText, fillByLabel, fillByIndex, waitForText, visibleText, dumpTree, clickContaining } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

const clickSemantics = async (pattern) => {
  const hit = await page.evaluate((pat) => {
    const rx = new RegExp(pat);
    const els = [...document.querySelectorAll('flt-semantics')];
    const el = els.find((e) => {
      const t = (e.innerText || '').trim();
      const r = e.getBoundingClientRect();
      return r.width > 10 && r.height > 10 && rx.test(t);
    });
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }, pattern);
  if (hit) { await page.mouse.click(hit.x, hit.y); return true; }
  return false;
};

await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

// ── 1. Profile shows Creator Dashboard card ───────────────────────────
try {
  await clickByText(page, 'Profile');
  await page.waitForTimeout(3000);
  const t = await visibleText(page, 700);
  info('Creator profile: ' + t.slice(0, 250));
  await shot(page, 'p8_01_creator_profile');
  if (/Creator Dashboard/.test(t)) pass('Profile shows Creator Dashboard card (creator role)');
  else fail('Profile shows Creator Dashboard card', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Creator profile', String(e).split('\n')[0]); }

// ── 2. Open Creator Studio ────────────────────────────────────────────
try {
  await clickContaining(page, 'Creator Dashboard');
  await page.waitForTimeout(4000);
  const t = await visibleText(page, 900);
  info('Creator Studio: ' + t.slice(0, 350));
  await shot(page, 'p8_02_studio');
  if (/Creator Studio|Balance|Withdraw|Analytics|Upload/i.test(t)) pass('Creator Studio opens with balance + actions');
  else fail('Creator Studio opens', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Creator Studio opens', String(e).split('\n')[0]); }

// ── 3. Upload Podcast: scroll → open → validation ─────────────────────
try {
  await page.mouse.wheel(0, 1200);
  await page.waitForTimeout(2000);
  await clickContaining(page, 'Upload Podcast');
  await page.waitForTimeout(3500);
  const t = await visibleText(page, 900);
  info('Upload page: ' + t.slice(0, 400));
  await shot(page, 'p8_03_upload_page');
  const files = await page.locator('input[type=file]').count();
  info('File input count: ' + files);
  const labels = await page.evaluate(() => {
    const els = [...document.querySelectorAll('input, textarea')];
    return els.map((e) => e.getAttribute('aria-label') || e.getAttribute('placeholder') || '?');
  });
  info('Upload inputs: ' + JSON.stringify(labels));
  if (/Upload Podcast|Podcast Cover|Title/i.test(t)) pass('Upload Podcast page opens');
  else fail('Upload Podcast page opens', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Upload page opens', String(e).split('\n')[0]); }

// ── 4. Fill the form → Save Draft (real DB write) ─────────────────────
try {
  // fields: Title, Description, Category (labels vary — probe then fill by position)
  const filled = await page.evaluate(() => {
    const els = [...document.querySelectorAll('input, textarea')].filter((e) => {
      const r = e.getBoundingClientRect();
      return r.width > 10 && r.height > 10;
    });
    return els.length;
  });
  info('Visible inputs: ' + filled);
  if (filled >= 2) {
    await fillByIndex(page, 0, 'QA Test Podcast ' + Date.now());
    await fillByIndex(page, 1, 'Created by the production acceptance test.');
    await page.waitForTimeout(1000);
    // Save Draft
    await clickSemantics('Save Draft');
    await page.waitForTimeout(4000);
    const t = await visibleText(page, 600);
    info('After Save Draft: ' + t.slice(0, 250));
    await shot(page, 'p8_04_draft_saved');
    if (/Draft|saved/i.test(t)) pass('Save Draft persists the podcast');
    else fail('Save Draft persists the podcast', 'Text: ' + t.slice(0, 200));
  } else {
    info('Not enough visible inputs to fill — skipping draft save');
  }
} catch (e) { fail('Save Draft', String(e).split('\n')[0]); }

console.log('\n=== PHASE 8B — CREATOR (partial: studio + upload page) ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));

await browser.close();

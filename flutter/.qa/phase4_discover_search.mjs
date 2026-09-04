import { launch, boot, shot, clickByText, fillByLabel, fillByIndex, waitForText, visibleText, dumpTree, pageText } from './helpers.mjs';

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

// ── 1. Discover tab renders sections ──────────────────────────────────
try {
  await clickByText(page, 'Discover');
  await page.waitForTimeout(4000);
  await shot(page, 'p4_01_discover');
  const t = await visibleText(page, 800);
  info('Discover text: ' + t.slice(0, 350));
  if (/Categories|Trending Creators|Trending Episodes|Trending:/i.test(t)) pass('Discover renders sections');
  else fail('Discover renders sections', 'Text: ' + t.slice(0, 200));
} catch (e) { fail('Discover renders sections', String(e).split('\n')[0]); }

// ── 2. Tap a Trending hashtag → opens search pre-filled ───────────────
try {
  const ok = await clickSemantics('^#[A-Za-z]{3,20}$');
  if (ok) {
    await page.waitForTimeout(3500);
    const t = await visibleText(page, 600);
    info('After hashtag tap: ' + t.slice(0, 250));
    await shot(page, 'p4_02_hashtag_search');
    if (/Search|Results|Trending/i.test(t)) pass('Trending hashtag opens search');
    else fail('Trending hashtag opens search', 'Text: ' + t.slice(0, 180));
  } else { info('No hashtag chip found'); }
} catch (e) { fail('Trending hashtag opens search', String(e).split('\n')[0]); }

// ── 3. Search: valid query ────────────────────────────────────────────
try {
  // ensure on the search screen (with an input labeled Search)
  const input = page.locator('input[aria-label*="Search" i]');
  try { await input.first().waitFor({ state: 'visible', timeout: 4000 }); } catch {
    await clickSemantics('^Search ');
    await page.waitForTimeout(2500);
  }
  await fillByIndex(page, 0, 'ai');
  await page.waitForTimeout(4000);
  const res = await visibleText(page, 800);
  info('Search "ai": ' + res.slice(0, 300));
  await shot(page, 'p4_03_search_ai');
  if (/Results|Podcasts|Creators|AI/i.test(res)) pass('Search returns results for "ai"');
  else fail('Search returns results for "ai"', 'Text: ' + res.slice(0, 200));
} catch (e) { fail('Search valid query', String(e).split('\n')[0] + ' text=' + (await visibleText(page, 150))); }

// ── 4. Search: no results ─────────────────────────────────────────────
try {
  await fillByIndex(page, 0, 'zzzzzzzzqq');
  await page.waitForTimeout(4000);
  const res = await visibleText(page, 700);
  info('Search gibberish: ' + res.slice(0, 250));
  await shot(page, 'p4_04_search_none');
  if (/no results|nothing found|No .* found/i.test(res)) pass('Search handles no-results state');
  else fail('Search handles no-results state', 'Text: ' + res.slice(0, 200));
} catch (e) { fail('Search no-results', String(e).split('\n')[0]); }

// ── 5. Search: clear → pre-search panel ───────────────────────────────
try {
  await fillByIndex(page, 0, '');
  await page.waitForTimeout(2500);
  const res = await visibleText(page, 500);
  info('After clear: ' + res.slice(0, 200));
  if (/Trending|History/i.test(res)) pass('Clearing search restores pre-search panel');
  else fail('Clearing search restores pre-search panel', 'Text: ' + res.slice(0, 150));
} catch (e) { fail('Search clear', String(e).split('\n')[0]); }

// ── 6. Search result → open details ───────────────────────────────────
try {
  await fillByIndex(page, 0, 'ai');
  await page.waitForTimeout(3500);
  const ok = await clickSemantics('^(?!Search|Results|Podcasts|Creators|Live Rooms|Episodes|All Results)[A-Za-z0-9 .&\'-:]{5,44}$');
  if (ok) {
    await page.waitForTimeout(4000);
    const t = await visibleText(page, 700);
    info('Opened result: ' + t.slice(0, 250));
    await shot(page, 'p4_05_result_detail');
    if (/Episodes|About|Play/i.test(t)) pass('Search result opens details');
    else fail('Search result opens details', 'Text: ' + t.slice(0, 200));
  } else { info('No result card found to open'); }
} catch (e) { fail('Open search result', String(e).split('\n')[0]); }

console.log('\n=== PHASE 4 — DISCOVER + SEARCH ===');
R.forEach((r) => console.log(r));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));

await browser.close();

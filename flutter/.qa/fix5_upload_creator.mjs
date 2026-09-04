import { launch, boot, shot, clickByText, clickContaining, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PASS = 'Creator!2026';

const { page, consoleErrors } = await launch({ width: 1440, height: 1000 });
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);

await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);

// Profile → Upload Podcast
try {
  await clickContaining(page, 'Profile', { timeout: 12000 });
  await page.waitForTimeout(3000);
  const t = await pageText(page);
  if (!/Creator Dashboard/i.test(t)) throw new Error('Creator Dashboard not visible: ' + t.slice(0, 120));
  await clickContaining(page, 'Creator Dashboard', { timeout: 12000 });
  await page.waitForTimeout(3000);
  const st = await pageText(page);
  if (!/Upload Podcast/i.test(st)) throw new Error('Upload Podcast not on studio: ' + st.slice(0, 140));
  await clickContaining(page, 'Upload Podcast', { timeout: 12000 });
  await page.waitForTimeout(3500);
  const ut = await pageText(page);
  const open = /New Podcast|Title|Description|Artwork|Cover|Save Draft|Publish/i.test(ut);
  await shot(page, 'fix5_upload_page');
  if (open) pass('Upload Podcast page opens without crash');
  else fail('Upload Podcast page opens without crash', ut.slice(0, 160));
} catch (e) {
  fail('Upload Podcast flow', String(e).split('\n')[0].slice(0, 140));
}

// Open again (double-open regression)
try {
  await page.goBack();
  await page.waitForTimeout(2000);
  await page.goBack(); // studio → profile
  await page.waitForTimeout(2000);
  await clickContaining(page, 'Creator Dashboard', { timeout: 12000 });
  await page.waitForTimeout(2500);
  await clickContaining(page, 'Upload Podcast', { timeout: 12000 });
  await page.waitForTimeout(2500);
  const ut2 = await pageText(page);
  if (/New Podcast|Save Draft/i.test(ut2)) pass('Upload Podcast reopens after back navigation');
  else fail('Upload Podcast reopens after back navigation', ut2.slice(0, 120));
} catch (e) {
  fail('Upload Podcast reopen', String(e).split('\n')[0].slice(0, 120));
}

console.log('\n=== FIX 5 — UPLOAD PODCAST (CREATOR) ===');
R.forEach((r) => console.log(r));
console.log(`\n${R.filter((r) => r.startsWith('[PASS]')).length}/${R.length} passed`);
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 180)));
await page.close();

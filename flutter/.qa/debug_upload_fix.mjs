import { launch, boot, shot, clickByText, clickContaining, visibleText, dumpTree } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);

await clickByText(page, 'Sign In').catch(() => {});
try {
  const inputs = await page.locator('input[aria-label*="mail" i], input[aria-label*="Email" i]').count();
  if (inputs === 0) {
    // not on auth screen — maybe session persisted; go to Profile first
    console.log('No email input found — session may be persisted');
  }
} catch {}

// If auth screen, log in
const emailInput = page.locator('input[aria-label*="Email" i], input[aria-label*="mail" i]').first();
if (await emailInput.count() > 0) {
  await emailInput.click();
  await page.keyboard.type(EMAIL, { delay: 10 });
  const pwd = page.locator('input[aria-label*="Password" i]').first();
  await pwd.click();
  await page.keyboard.type(PWD, { delay: 10 });
  await clickByText(page, 'Sign In');
  await page.waitForTimeout(6000);
}

await clickByText(page, 'Profile');
await page.waitForTimeout(3000);
await clickContaining(page, 'Creator Dashboard');
await page.waitForTimeout(4000);
await page.mouse.wheel(0, 1200);
await page.waitForTimeout(2000);
await clickContaining(page, 'Upload Podcast');
await page.waitForTimeout(5000);

const t = await visibleText(page, 1200);
console.log('=== PAGE TEXT ===');
console.log(t);

console.log('=== INPUT LABELS ===');
const labels = await page.evaluate(() => {
  const els = [...document.querySelectorAll('input, textarea')].filter((e) => {
    const r = e.getBoundingClientRect();
    return r.width > 10 && r.height > 10;
  });
  return els.map((e, i) => `${i}: tag=${e.tagName} label=${e.getAttribute('aria-label') || 'NONE'} placeholder=${e.getAttribute('placeholder') || 'NONE'}`);
});
labels.forEach((l) => console.log(l));

console.log('=== TREE (buttons/roles) ===');
const tree = await dumpTree(page, 120);
tree.slice(0, 60).forEach((l) => console.log(l));

console.log('=== CONSOLE ERRORS ===');
consoleErrors.slice(0, 10).forEach((e) => console.log(' ', e.slice(0, 200)));

await shot(page, 'dbg_upload_fix_open');
await browser.close();

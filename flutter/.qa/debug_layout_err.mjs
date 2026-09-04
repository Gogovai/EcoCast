import { launch, boot, clickByText, clickContaining, fillByLabel } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page } = await launch();
const full = [];
page.on('console', (msg) => {
  if (msg.type() === 'error') full.push(msg.text());
});
page.on('pageerror', (err) => full.push('PAGEERROR: ' + String(err)));

await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);
await clickByText(page, 'Profile');
await page.waitForTimeout(3000);
await clickContaining(page, 'Creator Dashboard');
await page.waitForTimeout(4000);
await page.mouse.wheel(0, 1200);
await page.waitForTimeout(2000);
await clickContaining(page, 'Upload Podcast');
await page.waitForTimeout(4500);

// scroll a bit to trigger rebuilds
await page.mouse.move(700, 600);
await page.mouse.wheel(0, 400);
await page.waitForTimeout(1500);
await page.mouse.wheel(0, 400);
await page.waitForTimeout(1500);
await page.mouse.wheel(0, 400);
await page.waitForTimeout(1500);

const idx = full.findIndex((e) => e.includes('RenderRepaintBoundary'));
console.log('Total console errors:', full.length);
if (idx >= 0) {
  console.log('=== FULL RepaintBoundary EXCEPTION ===');
  console.log(full[idx].slice(0, 3000));
} else {
  console.log('No RepaintBoundary exception captured; last errors:');
  full.slice(-6).forEach((e) => console.log(e.slice(0, 400)));
}
await browser.close();

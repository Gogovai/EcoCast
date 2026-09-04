import { launch, boot, shot, clickByText, fillByIndex, pageText, waitForText } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaTest!2345';

const { page, consoleErrors, netErrors } = await launch({ width: 1440, height: 1000 });
await boot(page);
await shot(page, 'diag_splash');

// Wait for auth screen
const auth = await waitForText(page, /Welcome back|Create your account|Sign In/i, 20000);
console.log('AUTH SCREEN:', auth ? 'yes' : 'NO — ' + (await pageText(page)).slice(0, 150));

await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await shot(page, 'diag_filled');
await clickByText(page, 'Sign In', { timeout: 10000 });
console.log('clicked Sign In');

// Poll for home
for (let i = 0; i < 30; i++) {
  await page.waitForTimeout(1500);
  const t = await pageText(page);
  if (/Good morning|Trending|Popular Creators|Discover|Library/i.test(t)) {
    console.log(`HOME reached at poll ${i}: ${t.slice(0, 200)}`);
    await shot(page, 'diag_home');
    break;
  }
  if (i === 29) console.log('NEVER REACHED HOME. Last text:', (await pageText(page)).slice(0, 300));
}

console.log('\nCONSOLE ERRORS:');
for (const e of consoleErrors.slice(0, 15)) console.log(' ', e);
console.log('\nNET ERRORS:');
for (const e of netErrors.slice(0, 15)) console.log(' ', e);

await page.close();

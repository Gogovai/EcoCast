import { launch, boot, clickByText, fillByLabel, waitForText, pageText } from './helpers.mjs';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);
await clickByText(page, 'Create Account');
await page.waitForTimeout(2500);
const email = 'qa.creator.' + Date.now() + '@echocast.app';
await fillByLabel(page, 'Full name', 'QA Creator Tester');
await fillByLabel(page, 'Email address', email);
await fillByLabel(page, 'Password', 'Creator!2026');
await fillByLabel(page, 'Confirm password', 'Creator!2026');
await clickByText(page, 'Create Account');
// poll for any snack / inline error for 10s
let found = null;
for (let i = 0; i < 20; i++) {
  const t = await pageText(page);
  if (/failed|already|rate|limit|error|Account created/i.test(t)) { found = t; break; }
  await page.waitForTimeout(500);
}
console.log('SNACK/ERR:', (found || 'NONE').slice(0, 400));
console.log('EMAIL=' + email);
console.log('CONSOLE:', JSON.stringify(consoleErrors.slice(0, 5)));
console.log('NET:', JSON.stringify(netErrors.slice(0, 5)));
await browser.close();

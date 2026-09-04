import { launch, boot, clickByText, clickByLabel, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(9000);

// Profile tab
await clickByText(page, 'Profile', { timeout: 12000 });
await page.waitForTimeout(3000);
await clickByLabel(page, 'Settings', { timeout: 12000 });
await page.waitForTimeout(3000);

const tree = await dumpTree(page, 300);
console.log('TREE:');
for (const l of tree) {
  if (/Light|Dark|System|Appearance|button/i.test(l)) console.log(l);
}
console.log('\nTEXT:', (await pageText(page)).slice(0, 300));
await page.close();

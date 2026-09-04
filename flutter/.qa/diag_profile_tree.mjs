import { launch, boot, clickByText, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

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
await page.waitForTimeout(3500);

const tree = await dumpTree(page, 300);
console.log('PROFILE TREE (top 60):');
let count = 0;
for (const l of tree) {
  if (count++ > 60) break;
  console.log(l);
}
console.log('\nTEXT:', (await pageText(page)).slice(0, 250));
await page.close();

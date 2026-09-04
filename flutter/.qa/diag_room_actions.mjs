import { launch, boot, clickByText, clickContaining, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(8000);

await clickContaining(page, 'Live', { timeout: 12000 });
await page.waitForTimeout(2500);
try {
  await clickContaining(page, 'Enter Room', { timeout: 12000 });
} catch {
  await clickContaining(page, 'Mindful Mornings', { timeout: 12000 });
}
await page.waitForTimeout(4000);

const tree = await dumpTree(page, 350);
console.log('LIVE ROOM TREE:');
for (const l of tree) {
  if (/heart|gift|speak|stage|hand|Say|Send|viewer|host|Speaker|Listener/i.test(l)) console.log(l);
}
console.log('\nTEXT:', (await pageText(page)).slice(0, 300));
await page.close();

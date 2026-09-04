import { launch, boot, shot, clickByText, fillByIndex, pageText, waitForText, dumpTree } from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await waitForText(page, /Welcome back|Sign In/i, 20000);
await fillByIndex(page, 0, EMAIL);
await fillByIndex(page, 1, PASS);
await clickByText(page, 'Sign In', { timeout: 10000 });
await page.waitForTimeout(6000);

// Home — find "See all"
const t = await pageText(page);
console.log('HOME text has See all:', /See all/i.test(t));
const tree = await dumpTree(page, 400);
const seeAll = tree.filter((l) => /See all/i.test(l));
console.log('See all nodes:');
for (const s of seeAll.slice(0, 10)) console.log(' ', s);

await page.close();

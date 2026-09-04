import { launch, boot, fillByLabel, clickByText, clickContaining, dumpTree, pageText } from './helpers.mjs';

const { browser, page } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', 'qa.creator.2026@echocast.app');
await fillByLabel(page, 'Password', 'Creator!2026');
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);
await clickByText(page, 'Profile');
await page.waitForTimeout(2500);
await clickContaining(page, 'Creator Dashboard');
await page.waitForTimeout(4000);
console.log('== STUDIO FULL TEXT:');
console.log((await pageText(page)).slice(0, 1200));
console.log('== STUDIO TREE:');
console.log((await dumpTree(page, 150)).join('\n'));
await browser.close();

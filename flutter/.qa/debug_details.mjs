import { launch, boot, shot, fillByLabel, clickByText, clickContaining, dumpTree } from './helpers.mjs';

const { browser, page } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', 'qa.accept.1786866520023@echocast.app');
await fillByLabel(page, 'Password', 'QaPass!2026');
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

// open search via the home pill (exact text match)
const pill = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  let best = null, bestArea = Infinity;
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Podcasts, creators, or live rooms' && r.width * r.height < bestArea) {
      best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = r.width * r.height;
    }
  }
  return best;
});
if (pill) await page.mouse.click(pill.x, pill.y); else console.log('PILL NOT FOUND');
await page.waitForTimeout(3000);

const inp = page.locator('input').first();
await inp.click();
await page.keyboard.type('Mindful', { delay: 12 });
await page.waitForTimeout(4000);

await clickContaining(page, 'Mindful Mornings');
await page.waitForTimeout(4000);

console.log('== DETAILS TREE:');
const tree = await dumpTree(page, 140);
console.log(tree.join('\n'));
await shot(page, 'dbg_details_tree');
await browser.close();

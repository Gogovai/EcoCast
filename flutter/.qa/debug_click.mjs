import { launch, boot, shot, pageText, dumpTree } from './helpers.mjs';

const { browser, page, consoleErrors, netErrors } = await launch();
await boot(page);

const reqs = [];
page.on('request', (r) => { if (r.url().includes('supabase')) reqs.push(r.method() + ' ' + r.url().split('/').slice(0, 6).join('/')); });

// Find all Sign In buttons with boxes
const btns = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('[role="button"]')) {
    const r = el.getBoundingClientRect();
    out.push({ text: (el.innerText || el.getAttribute('aria-label') || '').trim().slice(0, 40), x: r.x, y: r.y, w: r.width, h: r.height });
  }
  return out;
});
console.log('== buttons with boxes:');
btns.forEach((b) => console.log(`  "${b.text}" @ (${b.x},${b.y}) ${b.w}x${b.h}`));

// Click the first Sign In submit (largest one)
const target = btns.filter((b) => /^Sign In$/.test(b.text)).sort((a, b) => b.h - a.h)[0];
console.log('== clicking submit at', JSON.stringify(target));
await page.mouse.click(target.x + target.w / 2, target.y + target.h / 2);
await page.waitForTimeout(3000);
console.log('== after click text:', await pageText(page));
console.log('== supabase requests:', reqs.length);
reqs.slice(0, 10).forEach((r) => console.log('  ', r));
await shot(page, 'dbg_after_signin_click');
console.log('== console errors:', consoleErrors.length);
consoleErrors.forEach((e) => console.log('  ', e.slice(0, 160)));

await browser.close();

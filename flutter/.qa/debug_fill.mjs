import { launch, boot, shot, pageText, fillByLabel } from './helpers.mjs';

const { browser, page, consoleErrors } = await launch();
await boot(page);

const dumpInputs = async (tag) => {
  const inputs = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('input, textarea')) {
      const r = el.getBoundingClientRect();
      out.push({
        tag: el.tagName.toLowerCase(),
        label: el.getAttribute('aria-label') || '',
        value: (el.value || '').slice(0, 30),
        type: el.getAttribute('type') || '',
        x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height),
        id: el.id || '',
      });
    }
    return out;
  });
  console.log(`== inputs ${tag}:`);
  inputs.forEach((i) => console.log(`  <${i.tag}> id="${i.id}" label="${i.label}" type=${i.type} value="${i.value}" @(${i.x},${i.y}) ${i.w}x${i.h}`));
};

await dumpInputs('before fill');
await fillByLabel(page, 'Email address', 'test@ecocast.app');
await page.waitForTimeout(1200);
await dumpInputs('after email fill');
await shot(page, 'dbg_after_email_fill');
console.log('== console errors:', consoleErrors.length);
consoleErrors.forEach((e) => console.log('  ', e.slice(0, 150)));
await browser.close();

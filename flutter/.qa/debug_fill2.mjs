import { launch, boot, pageText, fillByLabel, clickByText } from './helpers.mjs';

const { browser, page, consoleErrors } = await launch();
await boot(page);

const dumpInputs = async (tag) => {
  const inputs = await page.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('input, textarea')) {
      const r = el.getBoundingClientRect();
      out.push({ label: el.getAttribute('aria-label') || '', value: (el.value || '').slice(0, 25), x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height) });
    }
    return out;
  });
  console.log(`== inputs ${tag}:`, JSON.stringify(inputs));
};

// Test 2 sequence: invalid email
await fillByLabel(page, 'Email address', 'notanemail');
await fillByLabel(page, 'Password', 'whatever123');
await clickByText(page, 'Sign In');
await page.waitForTimeout(2500);
console.log('after invalid submit text:', (await pageText(page)).slice(0, 220));
await dumpInputs('after invalid submit');

// Test 3 sequence: correct email + wrong password
try {
  await fillByLabel(page, 'Email address', 'test@ecocast.app');
  console.log('email refilled OK');
} catch (e) { console.log('email refill FAIL:', String(e).split('\n')[0]); }
await dumpInputs('after email refill');
try {
  await fillByLabel(page, 'Password', 'definitely-wrong-password-123');
  console.log('password refilled OK');
} catch (e) { console.log('password refill FAIL:', String(e).split('\n')[0]); }
await dumpInputs('after password refill');
try {
  await clickByText(page, 'Sign In');
  console.log('signin clicked OK');
} catch (e) { console.log('signin click FAIL:', String(e).split('\n')[0]); }
await page.waitForTimeout(4000);
console.log('after real submit text:', (await pageText(page)).slice(0, 300));
console.log('== console errors:', consoleErrors.length);
consoleErrors.forEach((e) => console.log('  ', e.slice(0, 140)));
await browser.close();

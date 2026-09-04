import { chromium } from 'playwright';

const browser = await chromium.launch({ channel: 'chrome', headless: false, args: ['--window-size=1440,900'] });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded', timeout: 120000 });
await page.waitForTimeout(25000);

const inputs = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('input, textarea, [role="textbox"]')) {
    out.push({
      tag: el.tagName,
      role: el.getAttribute('role'),
      label: el.getAttribute('aria-label'),
      type: el.getAttribute('type'),
      placeholder: el.getAttribute('placeholder'),
      id: el.id,
    });
  }
  return out;
});
console.log('== inputs:', JSON.stringify(inputs, null, 1));

// Try filling the email field via aria-label and check focus works
try {
  const email = page.getByRole('textbox', { name: 'Email address' }).first();
  await email.click();
  await email.fill('probe@test.local');
  await page.waitForTimeout(800);
  console.log('email fill OK');
} catch (e) {
  console.log('email fill FAILED:', String(e).split('\n')[0]);
}
await page.screenshot({ path: 'screenshots/probe_filled.png' });
await browser.close();

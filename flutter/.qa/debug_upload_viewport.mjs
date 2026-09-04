import { launch, boot, clickByText, clickContaining, fillByLabel } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page } = await launch();
await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);
await clickByText(page, 'Profile');
await page.waitForTimeout(3000);
await clickContaining(page, 'Creator Dashboard');
await page.waitForTimeout(4000);
await page.mouse.wheel(0, 1200);
await page.waitForTimeout(2000);
await clickContaining(page, 'Upload Podcast');
await page.waitForTimeout(4500);

const dump = async (tag) => {
  const info = await page.evaluate(() => {
    const inputs = [...document.querySelectorAll('input, textarea')].filter((e) => {
      const r = e.getBoundingClientRect();
      return r.width > 10 && r.height > 10;
    }).map((e, i) => `${i}:${e.tagName.toLowerCase()}[${(e.getAttribute('aria-label') || '').slice(0, 35).replace(/\n/g, ' ')}]@y${Math.round(e.getBoundingClientRect().y)}`);
    const btns = [...document.querySelectorAll('flt-semantics')].filter((el) => {
      const role = el.getAttribute('role');
      const r = el.getBoundingClientRect();
      return role === 'button' && r.width > 10 && r.height > 10;
    }).map((el) => `"${(el.innerText || '').trim().slice(0, 25)}"@y${Math.round(el.getBoundingClientRect().y)}`);
    return { inputs, btns };
  });
  console.log(`--- ${tag} ---`);
  console.log('  inputs:', info.inputs.join(' | ') || '(none)');
  console.log('  buttons:', info.btns.join(' | ') || '(none)');
};

await dump('900px open');

await page.setViewportSize({ width: 1440, height: 2400 });
await page.waitForTimeout(4000);
await dump('after resize 2400');

await page.setViewportSize({ width: 1440, height: 3600 });
await page.waitForTimeout(4000);
await dump('after resize 3600');

await browser.close();

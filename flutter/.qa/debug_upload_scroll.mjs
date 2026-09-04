import { launch, boot, shot, clickByText, clickContaining, fillByLabel, visibleText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors } = await launch();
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
  const inputs = await page.evaluate(() => {
    const els = [...document.querySelectorAll('input, textarea')].filter((e) => {
      const r = e.getBoundingClientRect();
      return r.width > 10 && r.height > 10;
    });
    return els.map((e, i) => `${i}:${e.tagName.toLowerCase()}[${(e.getAttribute('aria-label') || '').slice(0, 40).replace(/\n/g, ' ')}]`);
  });
  const buttons = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const out = [];
    for (const el of els) {
      const role = el.getAttribute('role');
      const r = el.getBoundingClientRect();
      if (role === 'button' && r.width > 10 && r.height > 10) {
        out.push(`"${(el.innerText || '').trim().slice(0, 30)}"@y${Math.round(r.y)}`);
      }
    }
    return out;
  });
  console.log(`--- ${tag} ---`);
  console.log('inputs:', inputs.join(' | ') || '(none)');
  console.log('buttons:', buttons.join(' | ') || '(none)');
};

await dump('start');
for (const dy of [500, 500, 500, 500, 600, 600, 700, 800]) {
  await page.mouse.wheel(0, dy);
  await page.waitForTimeout(1200);
  await dump(`+${dy} (cum ${[500,500,500,500,600,600,700,800].slice(0, [500,500,500,500,600,600,700,800].indexOf(dy)+1).reduce((a,b)=>a+b,0)})`);
}
await shot(page, 'dbg_upload_scrolled');
console.log('text tail:', (await visibleText(page, 2500)).slice(-400));
await browser.close();

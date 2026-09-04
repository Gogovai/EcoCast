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
    }).map((e, i) => `${i}:${e.tagName.toLowerCase()}[${(e.getAttribute('aria-label') || '').slice(0, 30).replace(/\n/g, ' ')}]`);
    const btns = [...document.querySelectorAll('flt-semantics')].filter((el) => {
      const role = el.getAttribute('role');
      const r = el.getBoundingClientRect();
      return role === 'button' && r.width > 10 && r.height > 10;
    }).map((el) => `"${(el.innerText || '').trim().slice(0, 25)}"@y${Math.round(el.getBoundingClientRect().y)}`);
    const scrollY = window.scrollY;
    const scene = document.querySelector('flutter-view, flt-scene-host, flt-semantics-host');
    return { inputs, btns, scrollY, sceneRect: scene ? JSON.stringify(scene.getBoundingClientRect()) : 'none' };
  });
  console.log(`--- ${tag} (window.scrollY=${info.scrollY}) ---`);
  console.log('  inputs:', info.inputs.join(' | ') || '(none)');
  console.log('  buttons:', info.btns.join(' | ') || '(none)');
  console.log('  scene:', info.sceneRect);
};

await dump('start');

// Click into the form (title input area) to give the flutter-view focus
const titleInput = page.locator('input').first();
await titleInput.click();
await page.waitForTimeout(800);
await dump('after click input');

// 1) wheel with mouse over the form
await page.mouse.move(700, 600);
await page.mouse.wheel(0, 600);
await page.waitForTimeout(1500);
await dump('wheel@600');

// 2) wheel again
await page.mouse.wheel(0, 600);
await page.waitForTimeout(1500);
await dump('wheel@1200');

// 3) keyboard PageDown
await page.keyboard.press('PageDown');
await page.waitForTimeout(1500);
await dump('pageDown');

// 4) keyboard End
await page.keyboard.press('End');
await page.waitForTimeout(1500);
await dump('end');

// 5) synthetic wheel on flutter-view
await page.evaluate(() => {
  const scene = document.querySelector('flutter-view, flt-scene-host') || document.body;
  const rect = scene.getBoundingClientRect();
  scene.dispatchEvent(new WheelEvent('wheel', {
    deltaY: 800, clientX: rect.x + rect.width / 2, clientY: rect.y + rect.height / 2, bubbles: true, cancelable: true,
  }));
});
await page.waitForTimeout(1500);
await dump('synthetic wheel');

// 6) synthetic wheel bigger + non-passive style
await page.evaluate(() => {
  const scene = document.querySelector('flutter-view, flt-scene-host') || document.body;
  const rect = scene.getBoundingClientRect();
  const opts = { deltaY: 2000, clientX: rect.x + rect.width / 2, clientY: rect.y + rect.height / 2, bubbles: true, cancelable: true };
  scene.dispatchEvent(new WheelEvent('wheel', opts));
  scene.dispatchEvent(new WheelEvent('wheel', opts));
});
await page.waitForTimeout(1500);
await dump('synthetic x2');

await browser.close();

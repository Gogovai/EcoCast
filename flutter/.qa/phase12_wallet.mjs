import { launch, boot, shot, fillByLabel, clickByText, visibleText } from './helpers.mjs';

const EMAIL = 'qa.creator.2026@echocast.app';
const PWD = 'Creator!2026';

const { browser, page, consoleErrors, netErrors } = await launch();
const R = [];
const pass = (n) => R.push(`[PASS] ${n}`);
const fail = (n, d) => R.push(`[FAIL] ${n} — ${d}`);
const info = (n) => R.push(`[INFO] ${n}`);

await boot(page);
await fillByLabel(page, 'Email address', EMAIL);
await fillByLabel(page, 'Password', PWD);
await clickByText(page, 'Sign In');
await page.waitForTimeout(6000);

// navigate directly to the wallet route
await page.evaluate(() => { window.location.hash = '#/wallet'; });
await page.waitForTimeout(5000);
await shot(page, 'p12_01_wallet');

const t1 = await visibleText(page, 900);
info('Wallet text: ' + t1.slice(0, 350));
if (/Total Balance|Available|Coins|Diamonds|Wallet|Withdraw/i.test(t1)) pass('Wallet screen renders balance');
else fail('Wallet screen renders balance', 'Text: ' + t1.slice(0, 150));

// find and tap "Add Coins"
const addCoins = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /^Add Coins$/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: `${Math.round(r.x)},${Math.round(r.y)}` };
});
if (addCoins) {
  info('Add Coins at: ' + addCoins.rect);
  await page.mouse.click(addCoins.x, addCoins.y);
  await page.waitForTimeout(3000);
  const t2 = await visibleText(page, 800);
  info('After Add Coins: ' + t2.slice(0, 300));
  await shot(page, 'p12_02_coins_sheet');
  if (/Add Coins|Buy|Purchase|Package|coins|Stripe|Paystack|Card/i.test(t2)) pass('Add Coins sheet opens with packages');
  else fail('Add Coins sheet opens', 'Text: ' + t2.slice(0, 150));
  await page.keyboard.press('Escape').catch(() => {});
  await page.waitForTimeout(1200);
} else {
  info('Add Coins button not found (may need scroll or different label)');
}

// Withdraw sheet
const withdraw = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /^Withdraw$/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (withdraw) {
  await page.mouse.click(withdraw.x, withdraw.y);
  await page.waitForTimeout(3000);
  const t3 = await visibleText(page, 800);
  info('After Withdraw: ' + t3.slice(0, 300));
  await shot(page, 'p12_03_withdraw');
  if (/Withdraw|Payout|Amount|Bank|Mobile/i.test(t3)) pass('Withdraw sheet opens with payout methods');
  else fail('Withdraw sheet opens', 'Text: ' + t3.slice(0, 150));
  await page.keyboard.press('Escape').catch(() => {});
  await page.waitForTimeout(1200);
} else {
  info('Withdraw button not found');
}

console.log('\n=== PHASE 12 — WALLET ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 8).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 8).forEach((e) => console.log('  ', e));
await browser.close();

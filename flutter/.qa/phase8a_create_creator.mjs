import { launch, boot, shot, clickByText, fillByLabel, waitForText, visibleText } from './helpers.mjs';

const { browser, page, consoleErrors } = await launch();
await boot(page);

const email = 'qa.creator.' + Date.now() + '@echocast.app';
const pwd = 'Creator!2026';

try {
  await clickByText(page, 'Create Account');
  await page.waitForTimeout(2500);
  await fillByLabel(page, 'Full name', 'QA Creator Tester');
  await fillByLabel(page, 'Email address', email);
  await fillByLabel(page, 'Password', pwd);
  await fillByLabel(page, 'Confirm password', pwd);
  await clickByText(page, 'Create Account');
  const t = await waitForText(page, 'Account created', 7000);
  console.log(t ? 'SIGNUP_OK' : 'SIGNUP_NO_SNACK');
  console.log('TEXT:', (await visibleText(page, 300)).slice(0, 200));
  await shot(page, 'p8a_signup');
} catch (e) { console.log('SIGNUP_FAIL', String(e).split('\n')[0]); }
console.log('CREATOR_EMAIL=' + email);

await browser.close();

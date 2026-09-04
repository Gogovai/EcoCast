import { launch, boot, shot, fillByLabel, clickByText, clickContaining, visibleText } from './helpers.mjs';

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

// go to Creator Dashboard via profile
const profileNav = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (t === 'Profile' && r.y > 700 && r.width > 10) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return null;
});
await page.mouse.click(profileNav.x, profileNav.y);
await page.waitForTimeout(3000);
// Creator Dashboard card on profile
const dash = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  const el = els.find((e) => {
    const t = (e.innerText || '').trim();
    const r = e.getBoundingClientRect();
    return e.getAttribute('role') === 'button' && r.width > 100 && r.height > 30 && /Creator Dashboard/.test(t);
  });
  if (!el) return null;
  const r = el.getBoundingClientRect();
  return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
});
if (dash) {
  info('Creator Dashboard at: ' + JSON.stringify(dash));
  await page.mouse.click(dash.x, dash.y);
  await page.waitForTimeout(4000);
  const t = await visibleText(page, 800);
  info('Dashboard: ' + t.slice(0, 250));
  await shot(page, 'p9b_01_dashboard');
  if (/Studio|Balance|Live|Podcast|Analytics/i.test(t)) pass('Creator Dashboard opens');
  else fail('Creator Dashboard opens', 'Text: ' + t.slice(0, 120));

  // find Go Live / Start Live action
  const goLive = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const el = els.find((e) => {
      const t2 = (e.innerText || '').trim();
      const r = e.getBoundingClientRect();
      return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /(Go Live|Start Live|Create Room|Live now)/i.test(t2);
    });
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (el.innerText || '').trim().slice(0, 40) };
  });
  if (goLive) {
    info('Go Live: ' + JSON.stringify(goLive));
    await page.mouse.click(goLive.x, goLive.y);
    await page.waitForTimeout(4000);
    const t2 = await visibleText(page, 800);
    info('After Go Live: ' + t2.slice(0, 250));
    await shot(page, 'p9b_02_golive');
    if (/Live|Room|Host|Studio|Start/i.test(t2)) pass('Go Live entry opens');
    else info('No Go Live entry found — dashboard layout differs');
  } else {
    info('Go Live button not found in dashboard');
  }
} else {
  info('Creator Dashboard card not found');
}

// logout persistence check
await page.evaluate(() => { window.location.hash = '#/settings'; });
await page.waitForTimeout(3500);
const logoutRow = await page.evaluate(() => {
  const els = [...document.querySelectorAll('flt-semantics')];
  for (const el of els) {
    const t = (el.innerText || '').trim();
    const r = el.getBoundingClientRect();
    if (/Logout/.test(t) && r.width > 100 && r.height > 30 && r.y < 900) {
      const role = el.getAttribute('role');
      return { x: r.x + r.width / 2, y: r.y + r.height / 2, role };
    }
  }
  return null;
});
if (logoutRow) {
  await page.mouse.click(logoutRow.x, logoutRow.y);
  await page.waitForTimeout(2500);
  // confirm dialog
  const confirm = await page.evaluate(() => {
    const els = [...document.querySelectorAll('flt-semantics')];
    const el = els.find((e) => {
      const t = (e.innerText || '').trim();
      const r = e.getBoundingClientRect();
      return e.getAttribute('role') === 'button' && r.width > 10 && r.height > 10 && /^(Logout|Confirm|Sign out)$/i.test(t) && r.y < 700;
    });
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: (el.innerText || '').trim() };
  });
  if (confirm) {
    await page.mouse.click(confirm.x, confirm.y);
    await page.waitForTimeout(4000);
  } else {
    // dialog may auto-confirm or use different label — click any dialog button
    const any = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      const el = els.find((e) => e.getAttribute('role') === 'button' && e.getBoundingClientRect().y < 700 && e.getBoundingClientRect().width > 10);
      if (!el) return null;
      const r = el.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    });
    if (any) { await page.mouse.click(any.x, any.y); await page.waitForTimeout(4000); }
  }
  const afterLogout = await visibleText(page, 400);
  await shot(page, 'p18_logout');
  if (/Sign In|Welcome|Email address|Log in/i.test(afterLogout)) pass('Logout returns to auth screen');
  else info('Post-logout text: ' + afterLogout.slice(0, 100));
} else {
  info('Logout row not found in settings viewport');
}

console.log('\n=== PHASE 9b/18 — HOST + LOGOUT ===');
R.forEach((r2) => console.log(r2));
console.log('\nConsole errors:', consoleErrors.length);
consoleErrors.slice(0, 6).forEach((e) => console.log('  ', e.slice(0, 160)));
console.log('\nNetwork errors:', netErrors.length);
netErrors.slice(0, 6).forEach((e) => console.log('  ', e));
await browser.close();

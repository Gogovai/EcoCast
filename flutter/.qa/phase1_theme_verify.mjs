import { chromium } from 'playwright';
const waitMs = (ms) => new Promise(r => setTimeout(r, ms));

const QA_EMAIL = 'qa.accept.1786866520023@echocast.app';
const QA_PASS  = 'QaPass!2026';
const BASE = 'http://localhost:8080';

async function login(page) {
  await page.goto(BASE, { waitUntil: 'networkidle', timeout: 30000 });
  await waitMs(5000);
  await page.evaluate(() => {
    const input = document.querySelector('input[aria-label="Email address"]');
    if (input) input.focus();
  });
  await waitMs(300);
  await page.keyboard.type(QA_EMAIL, { delay: 30 });
  await page.keyboard.press('Tab');
  await waitMs(300);
  await page.keyboard.type(QA_PASS, { delay: 30 });
  await waitMs(500);
  // Click the big submit button (y > 400, height > 40)
  const btn = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics[role="button"]')];
    for (const n of nodes) {
      if ((n.innerText || '').trim() === 'Sign In') {
        const r = n.getBoundingClientRect();
        if (r.y > 400 && r.height > 40) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
      }
    }
    return null;
  });
  if (btn) await page.mouse.click(btn.x, btn.y);
  for (let i = 0; i < 20; i++) {
    await waitMs(2000);
    const txt = await page.evaluate(() =>
      [...document.querySelectorAll('flt-semantics')].map(n => (n.innerText || '').trim()).filter(Boolean).join(' ')
    );
    if (txt.includes('Trending') || (txt.includes('Home') && txt.includes('Discover'))) return true;
  }
  return false;
}

async function clickTheme(page, mode) {
  await page.goto(`${BASE}/settings`, { waitUntil: 'networkidle', timeout: 20000 });
  await waitMs(3000);
  // Find and click the theme button
  const clicked = await page.evaluate((mode) => {
    const nodes = [...document.querySelectorAll('flt-semantics[role="button"]')];
    for (const n of nodes) {
      const t = (n.innerText || '').trim();
      if (t.toLowerCase() === mode.toLowerCase()) {
        n.click();
        return t;
      }
    }
    return null;
  }, mode);
  await waitMs(2000);
  return clicked;
}

async function navigate(page, route) {
  await page.goto(`${BASE}${route}`, { waitUntil: 'networkidle', timeout: 20000 });
  await waitMs(2500);
}

async function run() {
  const browser = await chromium.launch({ headless: false, channel: 'chrome' });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = context.pages()[0] || await context.newPage();
  const results = [];
  const pass = (l) => { results.push(`  [PASS] ${l}`); console.log(`  [PASS] ${l}`); };
  const fail = (l, m) => { results.push(`  [FAIL] ${l}: ${m}`); console.error(`  [FAIL] ${l}: ${m}`); };

  try {
    // ═══ LOGIN ═══
    console.log('\n── LOGIN ──');
    const loggedIn = await login(page);
    if (loggedIn) pass('Login → Home reached');
    else { fail('Login', 'could not reach home'); await browser.close(); return; }
    await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_01_home_dark.png' });

    // ═══ DARK MODE — all viewports ═══
    console.log('\n── DARK MODE ──');
    const darkBtn = await clickTheme(page, 'dark');
    if (darkBtn) pass(`Theme set to Dark via "${darkBtn}"`);
    else fail('Dark mode', 'button not found');

    const routes = [['/home','Home'],['/discover','Discover'],['/live','Live'],['/library','Library'],['/settings','Settings']];
    const vps = [[390,844,'mobile'],[768,1024,'tablet'],[1280,900,'desktop']];

    for (const [w,h,name] of vps) {
      await page.setViewportSize({ width: w, height: h });
      for (const [route,rname] of routes) {
        await navigate(page, route);
        await page.screenshot({ path: `flutter/.qa/screenshots/phase1_dark_${rname.toLowerCase()}_${name}.png` });
        const hasContent = await page.evaluate(() =>
          [...document.querySelectorAll('flt-semantics')].filter(n => (n.innerText || '').trim().length > 0).length > 5
        );
        if (hasContent) pass(`Dark ${rname} [${name}] rendered`);
        else fail(`Dark ${rname} [${name}]`, 'no content');
      }
    }

    // ═══ LIGHT MODE — all viewports ═══
    console.log('\n── LIGHT MODE ──');
    await page.setViewportSize({ width: 1280, height: 900 });
    const lightBtn = await clickTheme(page, 'light');
    if (lightBtn) pass(`Theme set to Light via "${lightBtn}"`);
    else fail('Light mode', 'button not found');

    for (const [w,h,name] of vps) {
      await page.setViewportSize({ width: w, height: h });
      for (const [route,rname] of routes) {
        await navigate(page, route);
        await page.screenshot({ path: `flutter/.qa/screenshots/phase1_light_${rname.toLowerCase()}_${name}.png` });
        const hasContent = await page.evaluate(() =>
          [...document.querySelectorAll('flt-semantics')].filter(n => (n.innerText || '').trim().length > 0).length > 5
        );
        if (hasContent) pass(`Light ${rname} [${name}] rendered`);
        else fail(`Light ${rname} [${name}]`, 'no content');
      }
    }

    // Check for white-on-light text issues
    await page.setViewportSize({ width: 1280, height: 900 });
    await navigate(page, '/home');
    const whiteOnLight = await page.evaluate(() => {
      const issues = [];
      for (const n of [...document.querySelectorAll('flt-semantics')]) {
        const s = getComputedStyle(n);
        const c = s.color || '', bg = s.backgroundColor || '';
        if ((c.includes('255, 255, 255') || c.includes('255,255,255')) &&
            (bg.includes('248') || bg.includes('249') || bg.includes('250') || bg.includes('0, 0, 0, 0')))
          issues.push({ text: (n.innerText || '').substring(0, 25), c, bg });
      }
      return issues;
    });
    if (whiteOnLight.length === 0) pass('Light mode — no white-on-light text');
    else fail('Light mode', `${whiteOnLight.length} white-on-light issues`);

    // ═══ SYSTEM MODE ═══
    console.log('\n── SYSTEM MODE ──');
    const sysBtn = await clickTheme(page, 'system');
    if (sysBtn) pass(`Theme set to System via "${sysBtn}"`);
    else fail('System mode', 'button not found');
    await navigate(page, '/home');
    await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_system_home.png' });
    pass('System mode home screenshot');

    // ═══ BOTTOM NAV ═══
    console.log('\n── BOTTOM NAV ──');
    await clickTheme(page, 'dark');
    await navigate(page, '/home');
    const navItems = await page.evaluate(() => {
      const nav = document.querySelector('flt-semantics[role="navigation"]');
      if (!nav) return [];
      return [...nav.querySelectorAll('flt-semantics')].map(n => (n.innerText || '').trim()).filter(Boolean);
    });
    if (navItems.length >= 4) pass(`Bottom nav: ${navItems.join(', ')}`);
    else fail('Bottom nav', `only ${navItems.length} items: ${navItems.join(', ')}`);

    // ═══ LOGIN SCREEN THEME ═══
    console.log('\n── LOGIN SCREEN ──');
    await page.evaluate(() => {
      const nodes = [...document.querySelectorAll('flt-semantics')];
      for (const n of nodes) {
        const t = (n.innerText || '').toLowerCase();
        if (t.includes('log out') || t.includes('sign out')) { n.click(); return; }
      }
    });
    await waitMs(4000);
    await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_login_dark.png' });
    pass('Login screen (dark) screenshot');

  } catch (e) {
    fail('Unexpected error', e.message);
  }

  console.log('\n══════════════════════════════════════');
  console.log('  PHASE 1 — THEME VERIFICATION');
  console.log('══════════════════════════════════════');
  results.forEach(r => console.log(r));
  const pc = results.filter(r => r.includes('[PASS]')).length;
  const fc = results.filter(r => r.includes('[FAIL]')).length;
  console.log(`\n  Total: ${pc} PASS, ${fc} FAIL`);
  console.log('══════════════════════════════════════\n');
  await browser.close();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });

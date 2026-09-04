import { chromium } from 'playwright';
const waitMs = (ms) => new Promise(r => setTimeout(r, ms));

const QA_EMAIL = 'qa.accept.1786866520023@echocast.app';
const QA_PASS  = 'QaPass!2026';
const BASE = 'http://localhost:8080';

async function run() {
  const browser = await chromium.launch({ headless: false, channel: 'chrome' });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = context.pages()[0] || await context.newPage();
  const errors = [];
  page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
  page.on('pageerror', e => errors.push('PAGE: ' + e.message));

  await page.goto(BASE, { waitUntil: 'networkidle', timeout: 30000 });
  await waitMs(5000);
  await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_01_login.png' });
  console.log('1. Login screen loaded');

  // Focus email input
  await page.evaluate(() => {
    const input = document.querySelector('input[aria-label="Email address"]');
    if (input) input.focus();
  });
  await waitMs(300);
  await page.keyboard.type(QA_EMAIL, { delay: 30 });
  await waitMs(300);
  
  // Tab to password
  await page.keyboard.press('Tab');
  await waitMs(300);
  await page.keyboard.type(QA_PASS, { delay: 30 });
  await waitMs(500);
  
  // Verify values
  const vals = await page.evaluate(() => [...document.querySelectorAll('input')].map(i => i.value));
  console.log('Inputs:', vals);

  // Clear errors before submit
  errors.length = 0;
  
  // Click the BIG Sign In button (the one at the bottom, y > 400)
  const btn = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics[role="button"]')];
    for (const n of nodes) {
      if ((n.innerText || '').trim() === 'Sign In') {
        const r = n.getBoundingClientRect();
        if (r.y > 400 && r.height > 40) {
          return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
        }
      }
    }
    return null;
  });
  console.log('Submit button:', btn);
  if (btn) await page.mouse.click(btn.x, btn.y);

  // Wait for navigation
  let homeReached = false;
  for (let i = 0; i < 20; i++) {
    await waitMs(2000);
    const txt = await page.evaluate(() =>
      [...document.querySelectorAll('flt-semantics')]
        .map(n => (n.innerText || '').trim())
        .filter(Boolean).join(' ')
    );
    if (txt.includes('Trending') || txt.includes('See All') || (txt.includes('Home') && txt.includes('Discover'))) {
      console.log(`[${i}] HOME REACHED`);
      homeReached = true;
      break;
    }
    if (errors.length > 0) {
      console.log(`[${i}] errors:`, errors.slice(0, 3));
      errors.length = 0;
    }
    if (i % 5 === 0) console.log(`[${i}] ${txt.substring(0, 100)}`);
  }

  if (!homeReached) {
    const txt = await page.evaluate(() =>
      [...document.querySelectorAll('flt-semantics')]
        .map(n => (n.innerText || '').trim())
        .filter(Boolean).join(' ').substring(0, 300)
    );
    console.log('Failed to reach home. Current:', txt);
    await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_02_login_failed.png' });
    console.log('ERRORS:', errors.slice(0, 5));
  } else {
    await page.screenshot({ path: 'flutter/.qa/screenshots/phase1_02_home.png' });
    console.log('2. Home reached — dark mode (default)');
  }

  await browser.close();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });

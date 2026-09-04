import { chromium } from 'playwright';
const waitMs = (ms) => new Promise(r => setTimeout(r, ms));

async function run() {
  const browser = await chromium.launch({ headless: false, channel: 'chrome' });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();

  // Listen for console errors
  page.on('console', msg => {
    if (msg.type() === 'error') console.log('CONSOLE ERROR:', msg.text());
  });
  page.on('pageerror', e => console.log('PAGE ERROR:', e.message));

  await page.goto('http://localhost:8080', { waitUntil: 'networkidle', timeout: 30000 });
  await waitMs(5000);
  
  console.log('=== DOM state ===');
  const inputs = await page.evaluate(() => {
    return [...document.querySelectorAll('input, textarea')].map(i => ({
      tag: i.tagName, type: i.type, value: i.value, ariaLabel: i.getAttribute('aria-label'), placeholder: i.placeholder,
    }));
  });
  console.log('Inputs found:', JSON.stringify(inputs, null, 2));
  
  // Try clicking on the email text area
  console.log('\n=== Trying to focus email field ===');
  const emailClicked = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    for (const n of nodes) {
      const t = (n.innerText || '').trim();
      if (t.toLowerCase().includes('email') || t.toLowerCase().includes('enter your email')) {
        n.click();
        return t;
      }
    }
    // Try role=textbox
    const boxes = [...document.querySelectorAll('flt-semantics[role="textbox"]')];
    if (boxes.length > 0) {
      boxes[0].click();
      return `textbox #0: ${boxes[0].innerText}`;
    }
    return null;
  });
  console.log('Email click result:', emailClicked);
  await waitMs(1000);
  
  // Check if input appeared
  const inputs2 = await page.evaluate(() => {
    return [...document.querySelectorAll('input, textarea')].map(i => ({
      tag: i.tagName, type: i.type, value: i.value, ariaLabel: i.getAttribute('aria-label'),
    }));
  });
  console.log('Inputs after focus:', JSON.stringify(inputs2, null, 2));
  
  // Type email
  await page.keyboard.type('qatester@ecocast.app', { delay: 30 });
  await waitMs(500);
  
  // Check value
  const val1 = await page.evaluate(() => {
    const i = document.querySelector('input, textarea');
    return i ? i.value : 'NO INPUT';
  });
  console.log('Input value after typing email:', val1);
  
  // Tab to password
  await page.keyboard.press('Tab');
  await waitMs(500);
  
  // Type password
  await page.keyboard.type('QaPass!2026', { delay: 30 });
  await waitMs(500);
  
  const vals = await page.evaluate(() => {
    return [...document.querySelectorAll('input, textarea')].map(i => i.value);
  });
  console.log('All input values:', vals);
  
  // Click Sign In
  console.log('\n=== Clicking Sign In ===');
  const signIn = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    for (const n of nodes) {
      const t = (n.innerText || '').trim();
      if (t === 'Sign In') {
        const r = n.getBoundingClientRect();
        return { text: t, x: r.x + r.width / 2, y: r.y + r.height / 2 };
      }
    }
    return null;
  });
  console.log('Sign In button:', signIn);
  
  if (signIn) {
    await page.mouse.click(signIn.x, signIn.y);
    console.log('Clicked Sign In at', signIn.x, signIn.y);
  }
  
  // Wait and check result
  for (let i = 0; i < 15; i++) {
    await waitMs(2000);
    const txt = await page.evaluate(() => {
      return [...document.querySelectorAll('flt-semantics')].map(n => (n.innerText || '').trim()).filter(Boolean).join(' ').substring(0, 300);
    });
    console.log(`[${i}] text:`, txt.substring(0, 200));
    if (txt.includes('Home') || txt.includes('Discover') || txt.includes('Trending')) {
      console.log('=== HOME REACHED ===');
      break;
    }
  }
  
  await page.screenshot({ path: 'flutter/.qa/screenshots/diag_login_final.png' });
  await browser.close();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });

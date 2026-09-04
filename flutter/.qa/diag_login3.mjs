import { chromium } from 'playwright';
const waitMs = (ms) => new Promise(r => setTimeout(r, ms));

async function run() {
  const browser = await chromium.launch({ headless: false, channel: 'chrome' });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();
  
  const errors = [];
  page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
  page.on('pageerror', e => errors.push(e.message));

  await page.goto('http://localhost:8080', { waitUntil: 'networkidle', timeout: 30000 });
  await waitMs(5000);

  // Find ALL "Sign In" nodes
  const signInNodes = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    const results = [];
    for (const n of nodes) {
      const t = (n.innerText || '').trim();
      if (t === 'Sign In') {
        const r = n.getBoundingClientRect();
        const role = n.getAttribute('role');
        const parent = n.parentElement;
        const parentRole = parent?.getAttribute('role');
        results.push({ text: t, x: r.x, y: r.y, w: r.width, h: r.height, role, parentRole });
      }
    }
    return results;
  });
  console.log('All Sign In nodes:', JSON.stringify(signInNodes, null, 2));

  // Fill email by clicking the semantic input first, then typing
  // Focus email
  const emailSemantic = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    for (const n of nodes) {
      const label = n.getAttribute('aria-label') || '';
      if (label.includes('Email') || (n.innerText || '').includes('Email')) {
        const r = n.getBoundingClientRect();
        return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
      }
    }
    return null;
  });
  
  if (emailSemantic) {
    await page.mouse.click(emailSemantic.x, emailSemantic.y);
    await waitMs(300);
  }
  
  // Focus the actual HTML input
  await page.evaluate(() => {
    const input = document.querySelector('input[aria-label="Email address"]');
    if (input) input.focus();
  });
  await waitMs(300);
  
  await page.keyboard.type('qatester@ecocast.app', { delay: 30 });
  await waitMs(300);
  
  // Tab to password
  await page.keyboard.press('Tab');
  await waitMs(300);
  await page.keyboard.type('QaPass!2026', { delay: 30 });
  await waitMs(500);
  
  // Verify input values
  const vals = await page.evaluate(() => [...document.querySelectorAll('input')].map(i => i.value));
  console.log('Input values:', vals);
  
  // Find the submit button - it's the LAST "Sign In" that's tappable/has a button role
  // OR it's the one inside a styled container (purple/green button)
  const submitBtn = await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    const signInNodes = [];
    for (const n of nodes) {
      if ((n.innerText || '').trim() === 'Sign In') {
        const r = n.getBoundingClientRect();
        signInNodes.push({ el: n, x: r.x + r.width / 2, y: r.y + r.height / 2, yTop: r.y, w: r.width, h: r.height });
      }
    }
    // The submit button is typically lower on the page (below inputs) and has a role=button
    // Pick the last one (most likely the submit button)
    if (signInNodes.length > 0) {
      const last = signInNodes[signInNodes.length - 1];
      return last;
    }
    return null;
  });
  console.log('Submit button:', JSON.stringify(submitBtn));

  // Clear console errors before clicking
  errors.length = 0;

  if (submitBtn) {
    console.log(`Clicking Sign In at (${submitBtn.x}, ${submitBtn.y})`);
    await page.mouse.click(submitBtn.x, submitBtn.y);
  }

  // Wait for navigation or error
  for (let i = 0; i < 20; i++) {
    await waitMs(1500);
    const txt = await page.evaluate(() => 
      [...document.querySelectorAll('flt-semantics')]
        .map(n => (n.innerText || '').trim())
        .filter(Boolean)
        .join(' ')
        .substring(0, 300)
    );
    if (txt.includes('Home') || txt.includes('Trending') || txt.includes('Discover')) {
      console.log(`[${i}] HOME REACHED!`);
      break;
    }
    if (errors.length > 0) {
      console.log(`[${i}] Console errors:`, errors.slice(0, 3));
      errors.length = 0;
    }
    if (i % 5 === 0) console.log(`[${i}] text: ${txt.substring(0, 100)}`);
  }

  const finalText = await page.evaluate(() => 
    [...document.querySelectorAll('flt-semantics')]
      .map(n => (n.innerText || '').trim())
      .filter(Boolean)
      .join(' ')
      .substring(0, 300)
  );
  console.log('Final state:', finalText);
  await page.screenshot({ path: 'flutter/.qa/screenshots/diag_login3_final.png' });

  if (errors.length > 0) console.log('All errors:', errors.slice(0, 5));
  await browser.close();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });

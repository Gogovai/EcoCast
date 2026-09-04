import { chromium } from 'playwright';
const waitMs = (ms) => new Promise(r => setTimeout(r, ms));

async function run() {
  const browser = await chromium.launch({ headless: false, channel: 'chrome' });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();

  page.on('console', msg => {
    if (msg.type() === 'error') console.log('CONSOLE ERROR:', msg.text());
  });

  await page.goto('http://localhost:8080', { waitUntil: 'networkidle', timeout: 30000 });
  await waitMs(5000);

  // Method 1: Use Playwright's fill() directly on input elements
  console.log('=== Method 1: page.fill() ===');
  try {
    const emailInput = page.locator('input[aria-label="Email address"]');
    await emailInput.waitFor({ state: 'visible', timeout: 5000 });
    await emailInput.click();
    await waitMs(300);
    // Clear and type using keyboard
    await emailInput.fill('qatester@ecocast.app');
    await waitMs(500);
    const v1 = await emailInput.inputValue();
    console.log('Email value:', v1);
  } catch (e) {
    console.log('Method 1 error:', e.message);
  }

  try {
    const passInput = page.locator('input[aria-label="Password"]');
    await passInput.waitFor({ state: 'visible', timeout: 5000 });
    await passInput.click();
    await waitMs(300);
    await passInput.fill('QaPass!2026');
    await waitMs(500);
    const v2 = await passInput.inputValue();
    console.log('Password value:', v2);
  } catch (e) {
    console.log('Method 1b error:', e.message);
  }

  // Check values
  const vals = await page.evaluate(() => {
    return [...document.querySelectorAll('input')].map(i => ({ label: i.getAttribute('aria-label'), value: i.value }));
  });
  console.log('Current input values:', JSON.stringify(vals));

  // Click Sign In
  await page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')];
    for (const n of nodes) {
      if (n.innerText?.trim() === 'Sign In') {
        n.click();
        return;
      }
    }
  });
  await waitMs(5000);

  let txt = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(n => n.innerText?.trim()).filter(Boolean).join(' ').substring(0, 200));
  console.log('After Sign In:', txt);

  if (!txt.includes('Home') && !txt.includes('Discover')) {
    // Method 2: Use dispatchEvent to set value and trigger input event
    console.log('\n=== Method 2: dispatchEvent ===');
    await page.goto('http://localhost:8080', { waitUntil: 'networkidle', timeout: 30000 });
    await waitMs(5000);

    await page.evaluate(() => {
      const emailInput = document.querySelector('input[aria-label="Email address"]');
      if (emailInput) {
        emailInput.focus();
        emailInput.value = 'qatester@ecocast.app';
        emailInput.dispatchEvent(new Event('input', { bubbles: true }));
        emailInput.dispatchEvent(new Event('change', { bubbles: true }));
      }
      const passInput = document.querySelector('input[aria-label="Password"]');
      if (passInput) {
        passInput.focus();
        passInput.value = 'QaPass!2026';
        passInput.dispatchEvent(new Event('input', { bubbles: true }));
        passInput.dispatchEvent(new Event('change', { bubbles: true }));
      }
    });
    await waitMs(1000);

    const vals2 = await page.evaluate(() => {
      return [...document.querySelectorAll('input')].map(i => ({ label: i.getAttribute('aria-label'), value: i.value }));
    });
    console.log('Method 2 values:', JSON.stringify(vals2));

    // Click Sign In via mouse
    const btn = await page.evaluate(() => {
      const nodes = [...document.querySelectorAll('flt-semantics')];
      for (const n of nodes) {
        if (n.innerText?.trim() === 'Sign In') {
          const r = n.getBoundingClientRect();
          return { x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height };
        }
      }
      return null;
    });
    console.log('Sign In button:', btn);
    if (btn) {
      await page.mouse.click(btn.x, btn.y);
      await waitMs(5000);
    }

    txt = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(n => n.innerText?.trim()).filter(Boolean).join(' ').substring(0, 200));
    console.log('After Sign In (method 2):', txt);
  }

  // Method 3: Use the approach that worked before - click the input's semantic, then type
  if (!txt.includes('Home') && !txt.includes('Discover')) {
    console.log('\n=== Method 3: semantic focus + keyboard ===');
    await page.goto('http://localhost:8080', { waitUntil: 'networkidle', timeout: 30000 });
    await waitMs(5000);

    // Click on the email semantic node
    const emailNode = await page.evaluate(() => {
      const nodes = [...document.querySelectorAll('flt-semantics')];
      for (const n of nodes) {
        if (n.innerText?.trim() === 'Email address') {
          const r = n.getBoundingClientRect();
          return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
        }
      }
      // Try clicking on the input's parent semantic
      const inputs = [...document.querySelectorAll('input')];
      if (inputs.length > 0) {
        const parent = inputs[0].closest('flt-semantics');
        if (parent) {
          const r = parent.getBoundingClientRect();
          return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
        }
      }
      return null;
    });
    console.log('Email node:', emailNode);
    
    if (emailNode) {
      await page.mouse.click(emailNode.x, emailNode.y);
      await waitMs(500);
      
      // Now check if input is focused
      const focused = await page.evaluate(() => {
        const i = document.activeElement;
        return i ? { tag: i.tagName, label: i.getAttribute('aria-label') } : null;
      });
      console.log('Focused element:', focused);
      
      // Type via keyboard
      await page.keyboard.type('qatester@ecocast.app', { delay: 30 });
      await waitMs(500);
      
      const v = await page.evaluate(() => document.querySelector('input')?.value || 'EMPTY');
      console.log('Email value after typing:', v);
    }

    // Tab to password
    await page.keyboard.press('Tab');
    await waitMs(300);
    
    // Type password
    await page.keyboard.type('QaPass!2026', { delay: 30 });
    await waitMs(500);
    
    const allVals = await page.evaluate(() => [...document.querySelectorAll('input')].map(i => i.value));
    console.log('All values:', allVals);
    
    // Click Sign In
    const btn3 = await page.evaluate(() => {
      const nodes = [...document.querySelectorAll('flt-semantics')];
      for (const n of nodes) {
        if (n.innerText?.trim() === 'Sign In') {
          const r = n.getBoundingClientRect();
          return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
        }
      }
      return null;
    });
    if (btn3) {
      await page.mouse.click(btn3.x, btn3.y);
      await waitMs(8000);
    }
    
    txt = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(n => n.innerText?.trim()).filter(Boolean).join(' ').substring(0, 300));
    console.log('Final text:', txt);
  }

  await page.screenshot({ path: 'flutter/.qa/screenshots/diag_login_final2.png' });
  await browser.close();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });

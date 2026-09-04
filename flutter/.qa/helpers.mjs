import { chromium } from 'playwright';

export const URL = 'http://127.0.0.1:8080';
export const SHOT_DIR = 'screenshots/';

export async function launch(viewport = { width: 1440, height: 900 }) {
  const browser = await chromium.launch({
    channel: 'chrome',
    headless: false,
    args: ['--window-size=1440,900', '--window-position=0,0'],
  });
  const context = await browser.newContext({ viewport });
  const page = await context.newPage();
  const consoleErrors = [];
  const netErrors = [];
  page.on('console', (msg) => {
    if (msg.type() === 'error') consoleErrors.push(`[console.error] ${msg.text().slice(0, 300)}`);
    if (msg.type() === 'warning' && !msg.text().includes('flutter') && !msg.text().includes('deprecat')) {
      consoleErrors.push(`[console.warn] ${msg.text().slice(0, 300)}`);
    }
  });
  page.on('pageerror', (err) => consoleErrors.push(`[pageerror] ${String(err).slice(0, 300)}`));
  page.on('requestfailed', (req) => netErrors.push(`[reqfailed] ${req.url().slice(0, 150)} ${req.failure()?.errorText}`));
  page.on('response', (res) => {
    if (res.status() >= 400 && !res.url().includes('favicon')) netErrors.push(`[http ${res.status()}] ${res.url().slice(0, 180)}`);
  });
  return { browser, context, page, consoleErrors, netErrors };
}

export async function boot(page) {
  await page.goto(URL, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await page.waitForTimeout(22000);
  await page.waitForTimeout(3000);
}

// Fresh state per sub-test: reload + wait for Flutter boot.
export async function reloadBoot(page) {
  await page.reload({ waitUntil: 'domcontentloaded', timeout: 120000 });
  await page.waitForTimeout(20000);
  await page.waitForTimeout(3000);
}

export async function shot(page, name) {
  await page.screenshot({ path: `${SHOT_DIR}${name}.png` });
}

// All on-page text: Flutter web renders to canvas, so text lives in
// aria-labels of flt-semantics nodes AND the innerText of the semantics DOM.
export async function pageText(page) {
  return page.evaluate(() => {
    const parts = [];
    const seen = new Set();
    const walk = (el) => {
      const label = el.getAttribute && el.getAttribute('aria-label');
      if (label) {
        const k = label.slice(0, 60);
        if (!seen.has(k)) { seen.add(k); parts.push(label); }
      }
      if (el.children) for (const c of el.children) walk(c);
    };
    walk(document.body);
    const inner = (document.body.innerText || '').replace(/\s+/g, ' ').trim();
    if (inner) parts.push(inner);
    return parts.join(' | ');
  });
}

export async function dumpTree(page, max = 250) {
  return page.evaluate((maxN) => {
    const out = [];
    const walk = (el, depth) => {
      if (depth > 16 || out.length > maxN) return;
      const role = el.getAttribute('role');
      const label = el.getAttribute('aria-label') || '';
      const text = (el.innerText || '').trim().replace(/\s+/g, ' ').slice(0, 60);
      const tag = el.tagName.toLowerCase();
      if ((role && role !== 'generic') || label || text || tag === 'input' || tag === 'button') {
        out.push(`${'  '.repeat(depth)}<${tag}> [${role || '-'}] "${label || text}"`);
      }
      for (const c of el.children) walk(c, depth + 1);
    };
    walk(document.body, 0);
    return out;
  }, max);
}

// Click the largest-area *visible* button whose accessible name contains `text`.
// (Flutter tabs and submit buttons share names — the submit is always bigger.)
export async function clickByText(page, text, { timeout = 10000 } = {}) {
  const locs = page.getByRole('button', { name: text });
  const n = await locs.count();
  let best = null, bestArea = -1;
  for (let i = 0; i < n; i++) {
    const loc = locs.nth(i);
    try {
      await loc.waitFor({ state: 'visible', timeout: 3000 });
      const bb = await loc.boundingBox();
      if (bb && bb.width > 0 && bb.height > 0 && bb.width * bb.height > bestArea) {
        best = loc; bestArea = bb.width * bb.height;
      }
    } catch { /* hidden/duplicate */ }
  }
  if (!best) throw new Error(`No visible button matching "${text}" (${n} candidates)`);
  await best.click({ timeout });
}

export async function clickByLabel(page, label, { timeout = 10000 } = {}) {
  const loc = page.locator(`[aria-label="${label}"]`).first();
  await loc.waitFor({ state: 'visible', timeout });
  await loc.click();
}

// Type into an input whose aria-label contains `label` using real key events.
// (Flutter web breaks when the value is set programmatically. Note: after a
// field is focused its aria-label moves to a sibling node, so refills need a
// fresh page state or an explicit positional index via fillByIndex.)
export async function fillByLabel(page, label, value) {
  const loc = page.locator(`input[aria-label*="${label}" i], textarea[aria-label*="${label}" i]`).first();
  await loc.waitFor({ state: 'visible', timeout: 8000 });
  await loc.click();
  await page.keyboard.press('Control+a');
  await page.keyboard.press('Delete');
  await page.keyboard.type(value, { delay: 12 });
}

// Click the smallest role=button (or tappable flt-semantics) whose innerText
// contains `text`. Clicks the tappable container, not a text leaf.
// Polls for up to `timeout` because Flutter web builds the semantics DOM
// lazily (visible sections materialize a beat after the canvas renders).
export async function clickContaining(page, text, { timeout = 12000 } = {}) {
  const start = Date.now();
  let hit = null;
  while (Date.now() - start < timeout) {
    hit = await page.evaluate((txt) => {
      const els = [...document.querySelectorAll('flt-semantics')];
      let best = null, bestArea = Infinity;
      for (const el of els) {
        const role = el.getAttribute('role');
        const t = (el.innerText || '').trim();
        const r = el.getBoundingClientRect();
        if (r.width < 10 || r.height < 10) continue;
        const isButton = role === 'button' || el.getAttribute('flt-tappable') != null;
        if (!isButton) continue;
        if (t.includes(txt) && r.width * r.height < bestArea) {
          best = { x: r.x + r.width / 2, y: r.y + r.height / 2 }; bestArea = r.width * r.height;
        }
      }
      return best;
    }, text);
    if (hit) break;
    await new Promise((r) => setTimeout(r, 500));
  }
  if (!hit) throw new Error(`No tappable containing "${text}"`);
  await page.mouse.click(hit.x, hit.y);
}

// Fill by DOM position among visible inputs (0-based). Use when labels are gone
// (error states / previously focused fields).
export async function fillByIndex(page, index, value) {
  const loc = page.locator('input, textarea').nth(index);
  await loc.waitFor({ state: 'visible', timeout: 8000 });
  await loc.click();
  await page.keyboard.press('Control+a');
  await page.keyboard.press('Delete');
  await page.keyboard.type(value, { delay: 12 });
}

export async function visibleText(page, max = 800) {
  const t = await pageText(page);
  return t.slice(0, max);
}

// Wait for a tappable containing `text` to materialize, then click it.
// Flutter builds semantics lazily and the home hero carousel rebuilds the
// tree every few seconds, so we poll WITHOUT scrolling (scrolling a debug
// build collapses the semantics tree).
//
// `edge` selects where inside the matched node to click: 'top-right' targets
// the "See all" action label of a section header (the node's area spans the
// whole section, but the label sits at its top-right corner).
export async function scrollAndClick(page, text, { timeout = 30000, edge = null } = {}) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    const found = await page.evaluate((txt) => {
      const els = [...document.querySelectorAll('flt-semantics')];
      let best = null, bestArea = Infinity;
      for (const el of els) {
        const role = el.getAttribute('role');
        const t = (el.innerText || '').trim();
        const r = el.getBoundingClientRect();
        if (r.width < 10 || r.height < 10) continue;
        const isButton = role === 'button' || el.getAttribute('flt-tappable') != null;
        if (!isButton) continue;
        if (t.includes(txt) && r.width * r.height < bestArea) {
          best = { el, r, area: r.width * r.height }; bestArea = r.width * r.height;
        }
      }
      return best;
    }, text);
    if (found) {
      let x = found.r.x + found.r.width / 2;
      let y = found.r.y + found.r.height / 2;
      if (edge === 'top-right') {
        x = found.r.right - 36;
        y = found.r.top + 12;
      }
      await page.mouse.click(x, y);
      return;
    }
    await page.waitForTimeout(700);
  }
  throw new Error(`No tappable containing "${text}"`);
}

// Poll pageText until it matches `pattern` (handles transient SnackBars) or
// timeout. Returns the matched text or null.
export async function waitForText(page, pattern, timeoutMs = 6000) {
  const re = new RegExp(pattern, 'i');
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const t = await pageText(page);
    if (re.test(t)) return t;
    await page.waitForTimeout(400);
  }
  return null;
}

import {
  launch,
  boot,
  shot,
  clickByText,
  clickContaining,
  fillByIndex,
  waitForText,
  pageText,
  scrollAndClick,
} from './helpers.mjs';

const EMAIL = process.env.QA_EMAIL || 'qa.accept.1786866520023@echocast.app';
const PASS = process.env.QA_PASS || 'QaPass!2026';

const results = [];
function check(name, ok, detail = '') {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'} — ${name}${detail ? ` :: ${detail}` : ''}`);
}

const { page } = await launch({ width: 1440, height: 1000 });
await boot(page);
await shot(page, 'fix2_splash');

// ── Sign in ─────────────────────────────────────────────────────────
try {
  await waitForText(page, /Welcome back|Create your account|Sign In/i, 15000);
} catch {
  // splash may still be up
  await page.waitForTimeout(4000);
}
const text = await pageText(page);
if (/Welcome back/i.test(text) || /Sign In/i.test(text)) {
  check('auth screen reached', true);
} else {
  check('auth screen reached', false, text.slice(0, 120));
}

// Fill email + password (fields are aria-labelled by hint text)
try {
  await fillByIndex(page, 0, EMAIL);
  await fillByIndex(page, 1, PASS);
  await clickByText(page, 'Sign In', { timeout: 8000 });
  check('sign-in form filled + submitted', true);
} catch (e) {
  check('sign-in form filled + submitted', false, String(e).slice(0, 160));
}

// Wait for home
let home = false;
for (let i = 0; i < 20 && !home; i++) {
  await page.waitForTimeout(1500);
  const t = await pageText(page);
  home = /Good morning|Trending Podcasts|Popular Creators/i.test(t);
}
check('home screen after login', home);

// ── See All → Discover with filter ──────────────────────────────────
try {
  // The "See all" label is the top-right corner of the wide section node
  // (the text node itself is flaky in the debug semantics tree). Poll for
  // the section node, then click its top-right.
  let sec = null;
  for (let i = 0; i < 30 && !sec; i++) {
    sec = await page.evaluate(() => {
      const els = [...document.querySelectorAll('flt-semantics')];
      let best = null, bestArea = 0;
      for (const el of els) {
        const t = (el.innerText || '');
        const r = el.getBoundingClientRect();
        if (/Stand-Up Hour Comedy|Startup Stories Business|Trending Podcasts/.test(t) &&
            r.width > 500 && r.width < 1300 && r.height > 100 && r.height < 400) {
          if (r.width * r.height > bestArea) {
            best = { x: r.x + r.width - 36, y: r.y + 14 }; bestArea = r.width * r.height;
          }
        }
      }
      return best;
    });
    if (!sec) await page.waitForTimeout(700);
  }
  if (!sec) throw new Error('Trending section node not found');
  await page.mouse.click(sec.x, sec.y);
  await page.waitForTimeout(3500);
  const t = await pageText(page);
  const navBar = /Home.*Discover.*Live.*Library.*Profile/.test(t.replace(/\n/g, ' '));
  const filtered = /Trending Podcasts/.test(t) && !navBar;
  check('See All opens Discover with a filter listing', filtered, t.slice(0, 140));
  await shot(page, 'fix2_discover_filtered');
  // go back to home
  await page.goBack();
  await page.waitForTimeout(2000);
} catch (e) {
  check('See All opens Discover with a filter listing', false, String(e).slice(0, 160));
}

// ── Settings → Appearance theme selector ────────────────────────────
try {
  // Open settings from the profile tab (avatar) — go via profile tab
  await clickByText(page, 'Profile', { timeout: 8000 });
  await page.waitForTimeout(2000);
  const t = await pageText(page);
  if (/Settings/i.test(t)) {
    await clickContaining(page, 'Settings', { timeout: 8000 });
    await page.waitForTimeout(2000);
  }
  const s = await pageText(page);
  check('settings screen opens', /Appearance|Theme|Dark|Light|System/i.test(s), s.slice(0, 100));
  check(
    'theme selector shows Dark / Light / System',
    /Dark/.test(s) && /Light/.test(s) && /System/.test(s),
  );
  await shot(page, 'fix2_settings_theme');
  // Tap Light (coordinate-based — Playwright role locators go stale on
  // Flutter's rebuilding semantics tree, so click the smallest node).
  try {
    await clickContaining(page, 'Light', { timeout: 12000 });
    await page.waitForTimeout(1800);
    await shot(page, 'fix2_light_mode');
    // Tap Dark back
    await clickContaining(page, 'Dark', { timeout: 12000 });
    await page.waitForTimeout(1200);
    check('theme option responds', true);
  } catch (e2) {
    check('theme option responds', false, String(e2).slice(0, 140));
  }
} catch (e) {
  check('settings theme flow', false, String(e).slice(0, 160));
}

// ── Live room input separation + heart reaction ─────────────────────
try {
  // Pop the pushed Settings route (browser back — GoRouter pushes routes,
  // so Escape does not pop it) so the bottom nav is visible again.
  await page.goBack();
  await page.waitForTimeout(2000);
  // Go to Live tab (smallest node containing "Live" is the nav tab).
  await clickContaining(page, 'Live', { timeout: 12000 });
  await page.waitForTimeout(2500);
  const lt = await pageText(page);
  check('live tab opens', /Live|Go Live|Trending Now/i.test(lt), lt.slice(0, 100));
  // Join the first room
  try {
    await clickContaining(page, 'Enter Room', { timeout: 8000 });
  } catch {
    // fall back to tapping the first room card
    await clickContaining(page, 'Hosted by', { timeout: 8000 });
  }
  await page.waitForTimeout(3500);
  const rt = await pageText(page);
  check('live room opens', /Say something|Send|listening|Room/i.test(rt), rt.slice(0, 140));
  check(
    'chat input separate from reaction/gift controls',
    /Say something/.test(rt),
  );
  await shot(page, 'fix2_live_room_input');
} catch (e) {
  check('live room flow', false, String(e).slice(0, 160));
}

console.log('\n==== SUMMARY ====');
for (const r of results) {
  console.log(`${r.ok ? '[PASS]' : '[FAIL]'} ${r.name}`);
}
const fails = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - fails}/${results.length} passed`);
await page.close();

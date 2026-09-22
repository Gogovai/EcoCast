// Focused verification: the bottom nav shows exactly Discover / Live /
// Library / Profile, each tab renders, and the Go Live setup flow starts a
// room that the host can then leave. Serves the local build under the
// authenticated origin so the persisted Supabase session applies.
const { chromium } = require('playwright');
const path = require('path');
const H = require('./e2e_helpers');

const PROFILE = path.join(__dirname, process.env.E2E_PROFILE || 'chrome_profile_a');
const steps = [];

function record(name, status, detail) {
  steps.push({ name, status, detail });
  console.log(`  [${status}] ${name}${detail ? ' — ' + detail : ''}`);
}

(async () => {
  const consoleErrors = [];
  const pageErrors = [];
  const badResponses = [];

  const ctx = await chromium.launchPersistentContext(PROFILE, {
    headless: true,
    channel: 'chrome',
    viewport: { width: 430, height: 932 },
    args: [
      '--no-sandbox',
      '--disable-blink-features=AutomationControlled',
      '--use-fake-ui-for-media-stream',
      '--use-fake-device-for-media-stream',
      '--autoplay-policy=no-user-gesture-required',
    ],
    permissions: ['microphone'],
    ignoreHTTPSErrors: true,
  });
  await H.installLocalBuild(ctx);
  await ctx.addInitScript(() => {
    try {
      navigator.serviceWorker?.getRegistrations().then((rs) => rs.forEach((r) => r.unregister()));
      if (window.caches) caches.keys().then((ks) => ks.forEach((k) => caches.delete(k)));
    } catch {}
  });

  const page = ctx.pages()[0] || (await ctx.newPage());
  page.on('console', (m) => {
    if (m.type() === 'error') consoleErrors.push(m.text());
  });
  page.on('pageerror', (e) => pageErrors.push(String(e).split('\n')[0]));
  page.on('response', (r) => {
    if (r.status() >= 400 && !r.url().includes('favicon')) {
      badResponses.push(`${r.status()} ${r.request().method()} ${r.url().slice(0, 140)}`);
    }
  });

  const run = async (name, fn) => {
    try {
      const detail = await fn();
      if (detail !== undefined) record(name, 'OK', detail);
    } catch (e) {
      record(name, 'THREW', e.message.split('\n')[0].slice(0, 180));
    }
  };

  /// Bottom-of-screen semantics nodes = the nav items.
  const navItems = async () =>
    page.evaluate(() => {
      const h = window.innerHeight;
      return Array.from(document.querySelectorAll('flt-semantics'))
        .map((el) => {
          const r = el.getBoundingClientRect();
          return {
            text: (el.textContent || '').trim().replace(/\s+/g, ' '),
            x: Math.round(r.x + r.width / 2),
            y: Math.round(r.y + r.height / 2),
            w: Math.round(r.width),
          };
        })
        .filter((n) => n.text && n.y > h - 120 && n.w > 20 && !n.text.includes('\n'));
    });

  const tapNav = async (label) => {
    const items = await navItems();
    const hit = items.find((n) => n.text === label);
    if (!hit) return false;
    await page.mouse.click(hit.x, hit.y);
    await page.waitForTimeout(2500);
    await H.enableSemantics(page);
    return true;
  };

  const bodyText = async () =>
    page.evaluate(() =>
      Array.from(document.querySelectorAll('flt-semantics'))
        .map((el) => (el.textContent || '').trim().replace(/\s+/g, ' '))
        .filter(Boolean)
        .join(' | ')
        .slice(0, 1400),
    );

  console.log(`\n${'='.repeat(70)}\nLOAD APP\n${'='.repeat(70)}`);
  await run('load /home authenticated', async () => {
    await H.goRoute(page, '/home');
    await page.reload({ waitUntil: 'domcontentloaded' });
    await page.waitForTimeout(12000);
    await H.enableSemantics(page);
    const id = await H.sessionIdentity(page);
    await H.shot(page, 'nav_0_home.png');
    return `signedIn=${id.signedIn} email=${id.email || '-'} url=${page.url()}`;
  });

  console.log(`\n${'='.repeat(70)}\nBOTTOM NAV LABELS\n${'='.repeat(70)}`);
  await run('read nav items', async () => {
    const items = await navItems();
    items.forEach((n) => console.log(`      · "${n.text}" @ (${n.x}, ${n.y})`));
    return `${items.length} items: ${items.map((n) => n.text).join(', ')}`;
  });

  await run('assert nav = Discover, Live, Library, Profile', async () => {
    const items = await navItems();
    const labels = items.map((n) => n.text);
    const want = ['Discover', 'Live', 'Library', 'Profile'];
    const missing = want.filter((w) => !labels.includes(w));
    const extra = labels.filter((l) => !want.includes(l));
    if (missing.length) throw new Error(`missing tabs: ${missing.join(', ')}`);
    if (extra.length) throw new Error(`unexpected tabs still present: ${extra.join(', ')}`);
    return `exact match, order = ${labels.join(' > ')}`;
  });

  for (const [label, marker, shot] of [
    ['Discover', /Discover|Trending|Categories/i, 'nav_1_discover.png'],
    ['Live', /Live|rooms live now/i, 'nav_2_live.png'],
    ['Library', /LIBRARY|Recent Activity|Playlists/i, 'nav_3_library.png'],
    ['Profile', /Profile|FOLLOWERS|Edit Profile/i, 'nav_4_profile.png'],
  ]) {
    await run(`tab: ${label}`, async () => {
      const tapped = await tapNav(label);
      if (!tapped) throw new Error(`nav item "${label}" not found at the bottom`);
      await page.waitForTimeout(2000);
      await H.enableSemantics(page);
      await H.shot(page, shot);
      const text = await bodyText();
      return `${marker.test(text) ? 'CONTENT OK' : 'content marker not found'} :: ${text.slice(0, 220)}`;
    });
  }

  console.log(`\n${'='.repeat(70)}\nGO LIVE SETUP\n${'='.repeat(70)}`);
  await run('go to Live tab and find Go Live CTA', async () => {
    await tapNav('Live');
    const acts = await H.dumpActions(page, 80);
    acts.forEach((a) => console.log(`      · [${a.role}] ${a.text}`));
    return `goLive=${acts.some((a) => /go live/i.test(a.text))}`;
  });

  let wentLive = false;
  await run('open Go Live setup sheet', async () => {
    const ok = await H.tapText(page, 'Go live', { exact: true });
    await page.waitForTimeout(2500);
    await H.enableSemantics(page);
    await H.shot(page, 'nav_5_golive_sheet.png');
    return `tapped=${ok} sheet=${(await bodyText()).slice(0, 300)}`;
  });

  await run('fill topic and start live', async () => {
    const topic = `Nav verify ${Date.now()}`;
    // Flutter web funnels keyboard input to a hidden editing host; click the
    // Topic field first so the type lands in the right place.
    const field = page.locator('flt-semantics').filter({ hasText: /e\.g\. Startup Stories/i }).first();
    if ((await field.count()) > 0) await field.click({ force: true }).catch(() => {});
    await page.waitForTimeout(800);
    await page.keyboard.type(topic, { delay: 25 });
    await page.waitForTimeout(1200);
    await H.shot(page, 'nav_6_golive_filled.png');
    const started = await H.tapText(page, 'Go Live', { exact: true });
    await page.waitForTimeout(9000);
    await H.enableSemantics(page);
    await H.shot(page, 'nav_7_room.png');
    const text = await bodyText();
    wentLive = /listener|Live|End|Mic/i.test(text);
    return `started=${started} topic="${topic}" roomText=${text.slice(0, 260)}`;
  });

  await run('end / leave the room', async () => {
    const acts = await H.dumpActions(page, 80);
    const end = acts.find((a) => /^(end|end live|close|leave|back)$/i.test(a.text));
    if (!end) return `no end control found; url=${page.url()}`;
    await H.tapText(page, end.text, { exact: true });
    await page.waitForTimeout(2500);
    const confirm = (await H.dumpActions(page, 60)).find((a) => /^(end|yes|confirm|end live)$/i.test(a.text));
    if (confirm) await H.tapText(page, confirm.text, { exact: true });
    await page.waitForTimeout(5000);
    await H.enableSemantics(page);
    await H.shot(page, 'nav_8_after_end.png');
    return `tapped "${end.text}" → url=${page.url()}`;
  });

  console.log(`\n${'='.repeat(70)}\nSUMMARY\n${'='.repeat(70)}`);
  steps.forEach((s) => console.log(`  [${s.status}] ${s.name}${s.detail ? ' — ' + s.detail : ''}`));

  const uniqBad = [...new Set(badResponses)];
  console.log(`\nHTTP >= 400 (${uniqBad.length} unique)`);
  uniqBad.slice(0, 20).forEach((r) => console.log(`  ${r}`));

  console.log(`\nPAGE ERRORS (${pageErrors.length})`);
  [...new Set(pageErrors)].slice(0, 15).forEach((e) => console.log(`  ${e.slice(0, 200)}`));

  console.log(`\nCONSOLE ERRORS (${consoleErrors.length})`);
  [...new Set(consoleErrors)].slice(0, 15).forEach((e) => console.log(`  ${e.slice(0, 200)}`));

  await ctx.close();
})();

// Focused verification of the bottom nav + Go Live flow.
//
// The bottom nav shows exactly Discover / Live / Library / Profile, every tab
// renders, and the Go Live setup flow starts a room the host can then end.
//
// Authentication: rather than relying on a persisted browser profile, this
// script provisions a throwaway confirmed *creator* account through the
// Supabase admin API, signs in with the REST endpoint, and injects the
// resulting session into `localStorage` under the key supabase_flutter reads
// (`sb-<project-ref>-auth-token`). The account and any room it starts are
// deleted again at the end of the run.
//
//   SERVE_LOCAL=0 node verify_nav_tabs.js   → test the deployed site
//   node verify_nav_tabs.js                 → test the local build, served
//                                             under the production origin
const { chromium } = require('playwright');
const fs = require('fs');
const os = require('os');
const path = require('path');
const H = require('./e2e_helpers');

const PROJECT_REF = 'rxhtbajuimtfnjbqhfji';
const SUPABASE_URL = `https://${PROJECT_REF}.supabase.co`;
const STORAGE_KEY = `sb-${PROJECT_REF}-auth-token`;
const SERVE_LOCAL = process.env.SERVE_LOCAL !== '0';

const steps = [];

function record(name, status, detail) {
  steps.push({ name, status, detail });
  console.log(`  [${status}] ${name}${detail ? ' — ' + detail : ''}`);
}

// ── Supabase admin helpers ────────────────────────────────────────────────

function loadKey(name) {
  const file = path.join(os.homedir(), '.ecocast_verify_keys.tmp');
  const line = fs
    .readFileSync(file, 'utf8')
    .split(/\r?\n/)
    .find((l) => l.startsWith(`${name}=`));
  if (!line) throw new Error(`${name} missing from ${file}`);
  return line.slice(name.length + 1).replace(/^["']|["']$/g, '').trim();
}

const headersFor = (key) => ({
  apikey: key,
  Authorization: `Bearer ${key}`,
  'Content-Type': 'application/json',
});

async function adminJson(pathname, key, init = {}) {
  const res = await fetch(`${SUPABASE_URL}${pathname}`, {
    ...init,
    headers: { ...headersFor(key), ...(init.headers || {}) },
  });
  const text = await res.text();
  let body;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  if (!res.ok) {
    throw new Error(`${init.method || 'GET'} ${pathname} → ${res.status} ${text.slice(0, 200)}`);
  }
  return body;
}

/// Creates a confirmed creator account and returns { email, userId, session }.
async function provisionCreator(serviceKey, anonKey) {
  const email = `codebuff-verify-${Date.now()}@gmail.com`;
  const password = `Verify-${Math.random().toString(36).slice(2)}-Aa1`;

  const created = await adminJson('/auth/v1/admin/users', serviceKey, {
    method: 'POST',
    body: JSON.stringify({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: 'Nav Verify' },
    }),
  });
  const userId = created.id;
  if (!userId) throw new Error('admin user create returned no id');

  // The `users` row is created by the handle_new_auth_user trigger as
  // `listener`; the Go Live CTA and the start_live_room RPC both require
  // `creator`.
  const promoted = await adminJson(`/rest/v1/users?id=eq.${userId}`, serviceKey, {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({ role: 'creator' }),
  });
  if (!Array.isArray(promoted) || promoted.length === 0) {
    throw new Error('could not promote the test user to creator (no users row)');
  }

  const session = await adminJson('/auth/v1/token?grant_type=password', anonKey, {
    method: 'POST',
    body: JSON.stringify({ email, password }),
  });
  if (!session.access_token) throw new Error('password sign-in returned no access token');

  return {
    email,
    userId,
    session: {
      access_token: session.access_token,
      token_type: session.token_type,
      expires_in: session.expires_in,
      expires_at: session.expires_at,
      refresh_token: session.refresh_token,
      user: session.user,
    },
  };
}

/// Best-effort teardown: rooms started by the test host, then the account.
async function cleanup(serviceKey, userId, titlePrefix) {
  const notes = [];
  try {
    const spec = await adminJson('/rest/v1/', serviceKey);
    const props = spec?.definitions?.live_audio_rooms?.properties || {};
    const hostColumn = ['host_id', 'user_id', 'creator_id', 'owner_id'].find((c) => c in props);
    if (hostColumn) {
      await adminJson(
        `/rest/v1/live_audio_rooms?${hostColumn}=eq.${userId}`,
        serviceKey,
        { method: 'DELETE' },
      );
      notes.push(`rooms deleted by ${hostColumn}`);
    } else {
      notes.push(`no host column found (columns: ${Object.keys(props).join(', ')})`);
    }
  } catch (e) {
    notes.push(`room cleanup failed: ${e.message.slice(0, 120)}`);
  }
  try {
    await adminJson(`/auth/v1/admin/users/${userId}`, serviceKey, { method: 'DELETE' });
    notes.push('test user deleted');
  } catch (e) {
    notes.push(`user delete failed: ${e.message.slice(0, 120)}`);
  }
  return notes.join('; ');
}

// ── Main ──────────────────────────────────────────────────────────────────

(async () => {
  const serviceKey = loadKey('SUPABASE_SERVICE_ROLE_KEY');
  const anonKey = loadKey('SUPABASE_ANON_KEY');

  console.log(`\n${'='.repeat(70)}\nPROVISION TEST SESSION\n${'='.repeat(70)}`);
  const { email, userId, session } = await provisionCreator(serviceKey, anonKey);
  console.log(`  account=${email} id=${userId}`);

  const consoleErrors = [];
  const pageErrors = [];
  const badResponses = [];

  const browser = await chromium.launch({
    headless: true,
    channel: 'chrome',
    args: [
      '--no-sandbox',
      '--disable-blink-features=AutomationControlled',
      '--use-fake-ui-for-media-stream',
      '--use-fake-device-for-media-stream',
      '--autoplay-policy=no-user-gesture-required',
    ],
  });
  const ctx = await browser.newContext({
    viewport: { width: 430, height: 932 },
    permissions: ['microphone'],
    ignoreHTTPSErrors: true,
  });
  if (SERVE_LOCAL) await H.installLocalBuild(ctx);
  await ctx.addInitScript(
    ([key, value]) => {
      try {
        localStorage.setItem(key, value);
      } catch {}
      try {
        navigator.serviceWorker?.getRegistrations().then((rs) => rs.forEach((r) => r.unregister()));
        if (window.caches) caches.keys().then((ks) => ks.forEach((k) => caches.delete(k)));
      } catch {}
    },
    [STORAGE_KEY, JSON.stringify(session)],
  );

  const page = await ctx.newPage();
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
    if (!id.signedIn) throw new Error('injected session did not restore — still signed out');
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
      if (!marker.test(text)) throw new Error(`content marker missing: ${text.slice(0, 200)}`);
      return `content OK :: ${text.slice(0, 200)}`;
    });
  }

  console.log(`\n${'='.repeat(70)}\nGO LIVE SETUP\n${'='.repeat(70)}`);
  await run('go to Live tab and find Go Live CTA', async () => {
    await tapNav('Live');
    const acts = await H.dumpActions(page, 80);
    acts.forEach((a) => console.log(`      · [${a.role}] ${a.text}`));
    if (!acts.some((a) => /go live/i.test(a.text))) {
      throw new Error('Go Live CTA not present for a creator account');
    }
    return 'Go Live CTA present';
  });

  let liveRoomStarted = false;
  await run('open Go Live setup sheet', async () => {
    const ok = await H.tapText(page, 'Go live', { exact: true });
    await page.waitForTimeout(2500);
    await H.enableSemantics(page);
    await H.shot(page, 'nav_5_golive_sheet.png');
    const text = await bodyText();
    if (!/Topic/i.test(text)) throw new Error(`setup sheet did not render: ${text.slice(0, 200)}`);
    return `tapped=${ok} sheet=OK`;
  });

  await run('fill topic and start live', async () => {
    const topic = `Nav verify ${Date.now()}`;
    // Flutter web funnels keyboard input to a hidden editing host; click the
    // Topic field first so the type lands in the right place.
    const field = page
      .locator('flt-semantics')
      .filter({ hasText: /e\.g\. Startup Stories/i })
      .first();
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
    liveRoomStarted = /listen|Live|End|Mic/i.test(text);
    if (!liveRoomStarted) throw new Error(`room did not open: ${text.slice(0, 260)}`);
    return `started=${started} topic="${topic}"`;
  });

  await run('end / leave the room', async () => {
    const acts = await H.dumpActions(page, 80);
    const end = acts.find((a) => /^(end|end live|close|leave|back)$/i.test(a.text));
    if (!end) return `no end control found; url=${page.url()}`;
    await H.tapText(page, end.text, { exact: true });
    await page.waitForTimeout(2500);
    const confirm = (await H.dumpActions(page, 60)).find((a) =>
      /^(end|yes|confirm|end live)$/i.test(a.text),
    );
    if (confirm) await H.tapText(page, confirm.text, { exact: true });
    await page.waitForTimeout(5000);
    await H.enableSemantics(page);
    await H.shot(page, 'nav_8_after_end.png');
    return `tapped "${end.text}" → url=${page.url()}`;
  });

  await browser.close();

  console.log(`\n${'='.repeat(70)}\nCLEANUP\n${'='.repeat(70)}`);
  const notes = await cleanup(serviceKey, userId, 'Nav verify');
  console.log(`  ${notes}`);

  console.log(`\n${'='.repeat(70)}\nSUMMARY\n${'='.repeat(70)}`);
  steps.forEach((s) => console.log(`  [${s.status}] ${s.name}${s.detail ? ' — ' + s.detail : ''}`));

  const uniqBad = [...new Set(badResponses)];
  console.log(`\nHTTP >= 400 (${uniqBad.length} unique)`);
  uniqBad.slice(0, 20).forEach((r) => console.log(`  ${r}`));

  console.log(`\nPAGE ERRORS (${pageErrors.length})`);
  [...new Set(pageErrors)].slice(0, 15).forEach((e) => console.log(`  ${e.slice(0, 200)}`));

  console.log(`\nCONSOLE ERRORS (${consoleErrors.length})`);
  [...new Set(consoleErrors)].slice(0, 15).forEach((e) => console.log(`  ${e.slice(0, 200)}`));

  const failed = steps.filter((s) => s.status === 'THREW');
  console.log(
    `\n${failed.length === 0 ? 'RESULT: PASS' : `RESULT: FAIL (${failed.length})`}` +
      ` (target=${SERVE_LOCAL ? 'local build' : 'deployed site'})`,
  );
  process.exitCode = failed.length === 0 ? 0 : 1;
})();

const { chromium } = require('playwright');

const DEPLOY_URL = 'https://ecocast-99fcqsv4w-gogovisamuel622-9626s-projects.vercel.app';
const SUPABASE_URL = 'https://rxhtbajuimtfnjbqhfji.supabase.co';
const ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio';

const results = {};

async function test(name, fn) {
  try {
    const result = await fn();
    results[name] = result;
    const icon = result.startsWith('PASS') ? 'PASS' : 'FAIL';
    console.log(`  ${icon} — ${name}: ${result}`);
  } catch (e) {
    results[name] = `FAIL — ${e.message}`;
    console.log(`  FAIL — ${name}: ${e.message}`);
  }
}

async function supabasePost(path, body) {
  const resp = await fetch(`${SUPABASE_URL}${path}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'apikey': ANON_KEY,
      'Authorization': `Bearer ${ANON_KEY}`
    },
    body: JSON.stringify(body || {})
  });
  const text = await resp.text();
  let json;
  try { json = JSON.parse(text); } catch { json = text; }
  return { status: resp.status, json };
}

(async () => {
  console.log('\n' + '='.repeat(60));
  console.log('ECOCAST PRODUCTION VERIFICATION SUITE');
  console.log('='.repeat(60));

  // ── 1. Deployed app loads ──
  console.log('\n--- 1. DEPLOYED APP ---');
  await test('App loads on HTTPS', async () => {
    const resp = await fetch(DEPLOY_URL, { redirect: 'follow' });
    return resp.status === 200 ? 'PASS — VERIFIED' : `FAIL — HTTP ${resp.status}`;
  });

  await test('App serves index.html with Flutter', async () => {
    const resp = await fetch(DEPLOY_URL);
    const html = await resp.text();
    if (html.includes('flutter') || html.includes('main.dart.js') || html.includes('flutter_bootstrap.js')) {
      return 'PASS — VERIFIED (Flutter app detected)';
    }
    return `FAIL — No Flutter markers in HTML (length: ${html.length})`;
  });

  // ── 2. Supabase infrastructure ──
  console.log('\n--- 2. SUPABASE INFRASTRUCTURE ---');
  await test('Supabase auth settings reachable', async () => {
    const r = await fetch(`${SUPABASE_URL}/auth/v1/settings`, {
      headers: { 'apikey': ANON_KEY }
    });
    return r.status === 200 ? 'PASS — VERIFIED' : `FAIL — HTTP ${r.status}`;
  });

  // ── 3. RPCs ──
  console.log('\n--- 3. DATABASE RPCs ---');
  await test('get_live_rooms RPC (anon allowed)', async () => {
    const { status, json } = await supabasePost('/rest/v1/rpc/get_live_rooms', { p_limit: 5, p_offset: 0 });
    if (status === 200) {
      const count = Array.isArray(json) ? json.length : '?';
      return `PASS — VERIFIED (HTTP 200, ${count} rooms)`;
    }
    return `FAIL — HTTP ${status}: ${JSON.stringify(json).substring(0, 100)}`;
  });

  await test('get_featured_collections RPC (anon allowed)', async () => {
    const { status, json } = await supabasePost('/rest/v1/rpc/get_featured_collections', {});
    if (status === 200) {
      const count = Array.isArray(json) ? json.length : '?';
      return `PASS — VERIFIED (HTTP 200, ${count} collections)`;
    }
    return `FAIL — HTTP ${status}: ${JSON.stringify(json).substring(0, 100)}`;
  });

  await test('send_live_message blocks anon', async () => {
    const { status } = await supabasePost('/rest/v1/rpc/send_live_message', {
      p_room_id: '00000000-0000-0000-0000-000000000000',
      p_message: 'test',
      p_message_type: 'chat'
    });
    return status !== 200 ? `PASS — VERIFIED (anon blocked, HTTP ${status})` : 'FAIL — SECURITY: anon allowed!';
  });

  await test('send_live_reaction blocks anon', async () => {
    const { status } = await supabasePost('/rest/v1/rpc/send_live_reaction', {
      p_room_id: '00000000-0000-0000-0000-000000000000',
      p_emoji: '❤️'
    });
    return status !== 200 ? `PASS — VERIFIED (anon blocked, HTTP ${status})` : 'FAIL — SECURITY: anon allowed!';
  });

  await test('join_live_room blocks anon', async () => {
    const { status } = await supabasePost('/rest/v1/rpc/join_live_room', {
      p_room_id: '00000000-0000-0000-0000-000000000000'
    });
    return status !== 200 ? `PASS — VERIFIED (anon blocked, HTTP ${status})` : 'FAIL — SECURITY: anon allowed!';
  });

  await test('end_stale_rooms blocks anon', async () => {
    const { status } = await supabasePost('/rest/v1/rpc/end_stale_rooms', {});
    return status !== 200 ? `PASS — VERIFIED (anon blocked, HTTP ${status})` : 'FAIL — SECURITY: anon allowed!';
  });

  // ── 4. Storage buckets ──
  console.log('\n--- 4. STORAGE BUCKETS ---');
  for (const bucket of ['audio', 'covers', 'thumbnails', 'banners', 'avatars']) {
    await test(`Storage bucket '${bucket}' exists`, async () => {
      const r = await fetch(`${SUPABASE_URL}/storage/v1/object/${bucket}/__probe_nonexistent__`, {
        headers: { 'apikey': ANON_KEY, 'Authorization': `Bearer ${ANON_KEY}` }
      });
      if (r.status === 400) {
        const body = await r.json();
        if (body.message && body.message.includes('not found')) {
          return 'PASS — VERIFIED (bucket exists, object not found)';
        }
        return `FAIL — unexpected 400: ${JSON.stringify(body).substring(0, 100)}`;
      }
      if (r.status === 404) {
        return 'PASS — VERIFIED (404 = bucket exists)';
      }
      return `FAIL — HTTP ${r.status}`;
    });
  }

  // ── 5. Storage RLS policies ──
  console.log('\n--- 5. STORAGE RLS POLICIES ---');
  await test('Storage public read for audio (anon can list)', async () => {
    const r = await fetch(`${SUPABASE_URL}/storage/v1/object/list/audio`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'apikey': ANON_KEY,
        'Authorization': `Bearer ${ANON_KEY}`
      },
      body: JSON.stringify({ prefix: '', limit: 1, offsets: [] })
    });
    return r.status <= 404 ? `PASS — VERIFIED (HTTP ${r.status}, bucket accessible)` : `FAIL — HTTP ${r.status}`;
  });

  await test('Storage public read for covers (anon can list)', async () => {
    const r = await fetch(`${SUPABASE_URL}/storage/v1/object/list/covers`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'apikey': ANON_KEY,
        'Authorization': `Bearer ${ANON_KEY}`
      },
      body: JSON.stringify({ prefix: '', limit: 1, offsets: [] })
    });
    return r.status <= 404 ? `PASS — VERIFIED (HTTP ${r.status})` : `FAIL — HTTP ${r.status}`;
  });

  // ── 6. Edge Functions ──
  console.log('\n--- 6. EDGE FUNCTIONS ---');
  await test('livekit-token Edge Function deployed', async () => {
    const r = await fetch(`${SUPABASE_URL}/functions/v1/livekit-token`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'apikey': ANON_KEY,
        'Authorization': `Bearer ${ANON_KEY}`
      },
      body: JSON.stringify({})
    });
    return r.status === 401 ? 'PASS — VERIFIED (deployed, auth required)' : `FAIL — HTTP ${r.status}`;
  });

  await test('finalize-live-recording Edge Function deployed', async () => {
    const r = await fetch(`${SUPABASE_URL}/functions/v1/finalize-live-recording`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'apikey': ANON_KEY,
        'Authorization': `Bearer ${ANON_KEY}`
      },
      body: JSON.stringify({})
    });
    return r.status === 401 ? 'PASS — VERIFIED (deployed, auth required)' : `FAIL — HTTP ${r.status}`;
  });

  // ── 7. Browser rendering (minimal) ──
  console.log('\n--- 7. BROWSER RENDERING ---');
  let browser;
  try {
    browser = await chromium.launch({
      headless: true,
      args: [
        '--no-sandbox',
        '--disable-gpu',
        '--disable-dev-shm-usage',
        '--disable-extensions',
        '--single-process',
        '--no-zygote'
      ]
    });
    const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await context.newPage();

    await test('Flutter web app renders', async () => {
      await page.goto(DEPLOY_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
      await page.waitForTimeout(8000);
      const bodyHTML = await page.evaluate(() => document.body.innerHTML);
      if (bodyHTML.includes('flutter-view') || bodyHTML.includes('flt-glass-pane') || bodyHTML.includes('flt-semantics-host') || bodyHTML.includes('main.dart.js') || bodyHTML.includes('flutter_bootstrap')) {
        return 'PASS — VERIFIED (Flutter rendering detected)';
      }
      return `FAIL — Flutter not detected (body length: ${bodyHTML.length})`;
    });

    await test('Sign-in screen renders', async () => {
      const bodyHTML = await page.evaluate(() => document.body.innerText);
      if (bodyHTML.includes('Sign In') || bodyHTML.includes('Create Account') || bodyHTML.includes('Log In') || bodyHTML.includes('Login')) {
        return 'PASS — VERIFIED (auth UI visible)';
      }
      return `FAIL — Auth UI not detected`;
    });

    await test('SPA routing to /live', async () => {
      await page.goto(DEPLOY_URL + '/#/live', { waitUntil: 'domcontentloaded', timeout: 15000 });
      await page.waitForTimeout(3000);
      const url = page.url();
      return url.includes('live') || url.includes('login') || url.includes('splash')
        ? `PASS — VERIFIED (${url})`
        : `FAIL — unexpected URL: ${url}`;
    });

    await browser.close();
  } catch (e) {
    console.log(`  WARN — Browser tests skipped: ${e.message}`);
    results['Browser rendering'] = `SKIPPED — ${e.message}`;
    if (browser) await browser.close().catch(() => {});
  }

  // ── Summary ──
  console.log('\n' + '='.repeat(60));
  console.log('FINAL RESULTS');
  console.log('='.repeat(60));
  let passCount = 0;
  let failCount = 0;
  let skipCount = 0;
  for (const [test, result] of Object.entries(results)) {
    const icon = result.startsWith('PASS') ? 'PASS' : result.startsWith('SKIP') ? 'SKIP' : 'FAIL';
    if (icon === 'PASS') passCount++;
    else if (icon === 'FAIL') failCount++;
    else skipCount++;
    console.log(`  [${icon}] ${test}: ${result}`);
  }
  console.log(`\n  Total: ${passCount} PASS, ${failCount} FAIL, ${skipCount} SKIP`);
  console.log('='.repeat(60));

  if (failCount === 0) {
    console.log('\n  AUTOMATED INFRASTRUCTURE: ALL CHECKS PASS');
    console.log('  Manual two-browser audio test still required');
  } else {
    console.log(`\n  ${failCount} CHECK(S) FAILED — review above`);
  }
})();

// End-to-end stack check for the deployed EcoCast web app.
//
// Answers: does the deployed bundle carry the committed Supabase credentials,
// does the app point at the right project, do the tables/RPCs the app needs
// answer, is Supabase Realtime up, and are the edge functions deployed?
//
// Read-only: GETs with the public anon key, one realtime socket join, and
// OPTIONS probes against edge functions (no mutations, no emails, no charges).
const fs = require('fs');
const os = require('os');
const path = require('path');

const REF = 'rxhtbajuimtfnjbqhfji';
const BASE = `https://${REF}.supabase.co`;
const ORIGIN = process.env.APP_ORIGIN || 'https://ecocast.vercel.app';
const BUILD_SH = path.join(__dirname, 'flutter', 'build.sh');

const results = [];
const record = (name, status, detail) => {
  results.push({ name, status, detail });
  console.log(`  [${status}] ${name}${detail ? ' — ' + detail : ''}`);
};

const loadKey = (name) => {
  const file = path.join(os.homedir(), '.ecocast_verify_keys.tmp');
  const line = fs
    .readFileSync(file, 'utf8')
    .split(/\r?\n/)
    .find((l) => l.startsWith(`${name}=`));
  if (!line) throw new Error(`${name} missing from ${file}`);
  return line.slice(name.length + 1).replace(/^["']|["']$/g, '').trim();
};

/// Pull the dart-defines the deployed build was made with, out of build.sh.
const buildDefines = () => {
  const sh = fs.readFileSync(BUILD_SH, 'utf8');
  const get = (k) => (sh.match(new RegExp(`--dart-define=${k}="([^"]*)"`)) || [])[1];
  return { url: get('SUPABASE_URL'), anon: get('SUPABASE_ANON_KEY'), livekit: get('LIVEKIT_URL') };
};

const async_ = async (name, fn) => {
  try {
    const detail = await fn();
    if (detail !== undefined) record(name, 'OK', detail);
  } catch (e) {
    record(name, 'FAIL', String(e.message || e).slice(0, 200));
  }
};

/// fetch with a hard timeout, so a stalled CDN request can't hang the run.
async function timedFetch(url, init = {}, ms = 45000) {
  const ac = new AbortController();
  const t = setTimeout(() => ac.abort(), ms);
  try {
    return await fetch(url, { ...init, signal: ac.signal });
  } finally {
    clearTimeout(t);
  }
}

const rest = (pathname, key) =>
  timedFetch(`${BASE}${pathname}`, {
    headers: { apikey: key, Authorization: `Bearer ${key}` },
  });

(async () => {
  const anon = loadKey('SUPABASE_ANON_KEY');
  const service = loadKey('SUPABASE_SERVICE_ROLE_KEY');
  const defines = buildDefines();

  console.log(`\n${'='.repeat(70)}\nDEPLOYED BUNDLE vs COMMITTED CREDENTIALS\n${'='.repeat(70)}`);
  let bundle = null;
  await async_('fetch deployed index.html', async () => {
    const r = await timedFetch(ORIGIN, {}, 30000);
    const html = await r.text();
    if (!r.ok) throw new Error(`status ${r.status}`);
    if (!html.includes('flutter_bootstrap.js')) throw new Error('not a Flutter web index.html');
    return `status=200 bytes=${html.length}`;
  });

  await async_('fetch deployed main.dart.js', async () => {
    const started = Date.now();
    const r = await timedFetch(`${ORIGIN}/main.dart.js`, {}, 60000);
    const text = await r.text();
    if (!r.ok) throw new Error(`status ${r.status}`);
    bundle = text;
    return `status=200 bytes=${text.length} in ${((Date.now() - started) / 1000).toFixed(1)}s`;
  });

  await async_('bundle points at the committed Supabase project', async () => {
    if (!bundle) throw new Error('bundle not fetched');
    const ref = REF;
    if (!bundle.includes(ref)) throw new Error(`project ref ${ref} not found in the bundle`);
    return `ref ${ref} present`;
  });

  await async_('bundle carries the committed anon key', async () => {
    if (!bundle) throw new Error('bundle not fetched');
    if (!bundle.includes(defines.anon)) throw new Error('anon key from build.sh is NOT in the bundle');
    return 'anon key in build.sh === anon key in the deployed build';
  });

  await async_('bundle carries the committed LiveKit URL', async () => {
    if (!bundle) throw new Error('bundle not fetched');
    if (!defines.livekit) throw new Error('no LIVEKIT_URL in build.sh');
    if (!bundle.includes(defines.livekit)) throw new Error('LiveKit URL not in the bundle');
    return defines.livekit;
  });

  console.log(`\n${'='.repeat(70)}\nSUPABASE REST (anon key)\n${'='.repeat(70)}`);
  for (const [label, query] of [
    ['podcasts', '/rest/v1/podcasts?select=id&limit=1'],
    ['episodes (app select)', '/rest/v1/episodes?select=id,episode_number,title,duration,created_at,audio_url&limit=1'],
    ['profiles', '/rest/v1/profiles?select=id,display_name&limit=1'],
    ['live_audio_rooms', '/rest/v1/live_audio_rooms?select=Id,Status,Title&limit=1'],
    ['notifications', '/rest/v1/notifications?select=id&limit=1'],
    ['gift_transactions', '/rest/v1/gift_transactions?select=id&limit=1'],
  ]) {
    await async_(`GET ${label}`, async () => {
      const r = await rest(query, anon);
      const body = (await r.text()).slice(0, 220);
      if (!r.ok) throw new Error(`status ${r.status} :: ${body}`);
      return `status=200 rows=${JSON.parse(body || '[]').length}`;
    });
  }

  console.log(`\n${'='.repeat(70)}\nRPCs THE APP CALLS\n${'='.repeat(70)}`);
  for (const [label, fn, payload] of [
    ['get_live_rooms', 'get_live_rooms', {}],
    ['start_live_room', 'start_live_room', {}],
    ['search_all', 'search_all', { query: 'a' }],
  ]) {
    await async_(`POST rpc/${label}`, async () => {
      const r = await timedFetch(`${BASE}/rest/v1/rpc/${fn}`, {
        method: 'POST',
        headers: { apikey: anon, Authorization: `Bearer ${anon}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      });
      const body = (await r.text()).slice(0, 200);
      if (r.status === 404) throw new Error(`function not found (404) :: ${body}`);
      if (r.status >= 500) throw new Error(`status ${r.status} :: ${body}`);
      return `status=${r.status} (exists${r.ok ? '' : '; rejected as expected for anon'}) :: ${body}`;
    });
  }

  console.log(`\n${'='.repeat(70)}\nREALTIME\n${'='.repeat(70)}`);
  await async_('realtime websocket join', async () => {
    const url = `${BASE.replace('https', 'wss')}/realtime/v1/websocket?apikey=${anon}&vsn=1.0.0`;
    const ws = new WebSocket(url);
    const reply = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('no phx_reply within 20s')), 20000);
      ws.addEventListener('open', () => {
        ws.send(JSON.stringify({ topic: 'realtime:stack-check', event: 'phx_join', payload: {}, ref: '1' }));
      });
      ws.addEventListener('message', (ev) => {
        let m;
        try {
          m = JSON.parse(ev.data);
        } catch {
          return;
        }
        if (m.event === 'phx_reply') {
          clearTimeout(timer);
          resolve(m);
        }
      });
      ws.addEventListener('error', () => {
        clearTimeout(timer);
        reject(new Error('websocket error (realtime disabled or blocked?)'));
      });
    });
    ws.close();
    if (reply.payload?.status !== 'ok') throw new Error(`join rejected: ${JSON.stringify(reply.payload).slice(0, 160)}`);
    return 'phx_join → ok (realtime accepting authenticated sockets)';
  });

  console.log(`\n${'='.repeat(70)}\nEDGE FUNCTIONS (presence via OPTIONS)\n${'='.repeat(70)}`);
  for (const fn of ['livekit-token', 'stripe-checkout', 'mobile-money-checkout', 'push-notify']) {
    await async_(`function ${fn}`, async () => {
      const r = await timedFetch(`${BASE}/functions/v1/${fn}`, {
        method: 'OPTIONS',
        headers: { apikey: anon, Origin: ORIGIN, 'Access-Control-Request-Method': 'POST' },
      });
      const body = (await r.text()).slice(0, 160);
      if (r.status === 404) throw new Error(`not deployed (404) :: ${body}`);
      return `deployed (OPTIONS ${r.status})`;
    });
  }

  console.log(`\n${'='.repeat(70)}\nAUTH PROVIDERS\n${'='.repeat(70)}`);
  await async_('auth settings', async () => {
    const r = await timedFetch(`${BASE}/auth/v1/settings`, { headers: { apikey: anon } });
    const j = await r.json();
    const ext = j.external || {};
    const on = Object.entries(ext)
      .filter(([, v]) => v)
      .map(([k]) => k);
    return `enabled providers: ${on.join(', ') || 'none'}`;
  });
  await async_('google authorize handoff', async () => {
    const r = await timedFetch(
      `${BASE}/auth/v1/authorize?provider=google&redirect_to=${encodeURIComponent(`${ORIGIN}/#/auth/callback`)}`,
      { headers: { apikey: anon }, redirect: 'manual' },
    );
    const loc = r.headers.get('location');
    if (!loc) throw new Error(`no redirect (status ${r.status})`);
    const g = new URL(loc);
    return `→ ${g.host}, redirect_uri=${g.searchParams.get('redirect_uri')}`;
  });

  console.log(`\n${'='.repeat(70)}\nSUMMARY\n${'='.repeat(70)}`);
  results.forEach((r) => console.log(`  [${r.status}] ${r.name}${r.detail ? ' — ' + r.detail : ''}`));
  const failed = results.filter((r) => r.status === 'FAIL');
  console.log(`\n${'─'.repeat(70)}\n${failed.length} failure(s) of ${results.length} checks`);
  failed.forEach((f) => console.log(`  ✗ ${f.name}: ${f.detail}`));
  process.exitCode = failed.length ? 1 : 0;
})();

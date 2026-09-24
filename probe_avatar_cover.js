// Read-only probe: (1) profiles.avatar_url reality, (2) covers bucket objects,
// (3) recent live rooms' CoverImageUrl. No writes, no auth.
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const URL_ = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ANON = sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1];
const H = { apikey: ANON, Authorization: `Bearer ${ANON}` };

async function get(path, opts = {}) {
  const r = await fetch(`${URL_}${path}`, { ...opts, headers: { ...H, ...(opts.headers || {}) } });
  return { status: r.status, body: await r.text() };
}

(async () => {
  // 1. Sample profile avatars
  const prof = await get('/rest/v1/profiles?select=id,display_name,avatar_url&order=created_at.desc&limit=12');
  console.log('== profiles (status ' + prof.status + ') ==');
  try {
    for (const p of JSON.parse(prof.body)) {
      console.log(`  ${(p.display_name || '?').padEnd(18)} avatar_url=${p.avatar_url ? p.avatar_url.slice(0, 90) : 'NULL/empty'}`);
    }
  } catch { console.log(prof.body.slice(0, 300)); }

  // 2. Counts with/without avatar
  const withAv = await get('/rest/v1/profiles?select=id&avatar_url=not.is.null&limit=1');
  const noAv = await get('/rest/v1/profiles?select=id&avatar_url=is.null&limit=1');
  console.log('  has-avatar sample status:', withAv.status, '| is-null sample status:', noAv.status);
  console.log('  with avatar:', withAv.body.slice(0, 120));
  console.log('  without   :', noAv.body.slice(0, 120));

  // 3. covers bucket — public object listing
  const list = await fetch(`${URL_}/storage/v1/object/list/covers`, {
    method: 'POST',
    headers: { ...H, 'Content-Type': 'application/json' },
    body: JSON.stringify({ prefix: '', limit: 20, sortBy: { column: 'created_at', order: 'desc' } }),
  });
  console.log('== covers bucket (status ' + list.status + ') ==');
  const lb = await list.text();
  try {
    const arr = JSON.parse(lb);
    if (!Array.isArray(arr)) console.log(' ', lb.slice(0, 400));
    else {
      console.log('  objects:', arr.length);
      for (const o of arr) console.log(`   ${o.name}  ${o.created_at || ''}  ${o.metadata ? JSON.stringify(o.metadata).slice(0, 70) : ''}`);
    }
  } catch { console.log(' ', lb.slice(0, 400)); }

  // 4. Recent rooms + cover
  const rooms = await get('/rest/v1/live_audio_rooms?select=Title,Status,CoverImageUrl,StartedAt&order=StartedAt.desc&limit=8');
  console.log('== recent rooms (status ' + rooms.status + ') ==');
  try {
    for (const r of JSON.parse(rooms.body)) {
      console.log(`  [${r.Status}] ${(r.Title || '').slice(0, 24).padEnd(26)} cover=${r.CoverImageUrl ? 'YES' : 'no'}  ${r.StartedAt || ''}`);
    }
  } catch { console.log(rooms.body.slice(0, 300)); }

  // 5. Fetch newest cover publicly
  try {
    const arr = JSON.parse(await (await fetch(`${URL_}/storage/v1/object/list/covers`, {
      method: 'POST', headers: { ...H, 'Content-Type': 'application/json' },
      body: JSON.stringify({ prefix: '', limit: 1, sortBy: { column: 'created_at', order: 'desc' } }),
    })).text());
    if (Array.isArray(arr) && arr.length) {
      const pub = `${URL_}/storage/v1/object/public/covers/${arr[0].name}`;
      const img = await fetch(pub, { headers: { Range: 'bytes=0-100' } });
      console.log('== newest cover fetch:', img.status, pub);
    } else console.log('== no cover objects at all');
  } catch (e) { console.log('cover fetch failed:', e.message); }
})();

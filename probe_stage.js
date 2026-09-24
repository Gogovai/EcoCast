// Read-only probe: why the live-room backdrop, stage avatars, and bible text
// don't show. GETs with the public anon key only — no mutations.
const fs = require('fs');
const os = require('os');
const path = require('path');

const REF = 'rxhtbajuimtfnjbqhfji';
const BASE = `https://${REF}.supabase.co`;
const BUILD_SH = path.join(__dirname, 'flutter', 'build.sh');

const anon = (() => {
  const sh = fs.readFileSync(BUILD_SH, 'utf8');
  return (sh.match(/--dart-define=SUPABASE_ANON_KEY="([^"]*)"/) || [])[1];
})();
if (!anon) throw new Error('anon key not found in build.sh');

async function rest(pathname) {
  const r = await fetch(`${BASE}${pathname}`, {
    headers: { apikey: anon, Authorization: `Bearer ${anon}` },
  });
  const text = await r.text();
  let json = null;
  try { json = JSON.parse(text); } catch {}
  return { status: r.status, json, text: text.slice(0, 300) };
}

async function head(url) {
  try {
    const r = await fetch(url, { method: 'GET', headers: { Range: 'bytes=0-64' } });
    return `${r.status} (${r.headers.get('content-type') || '?'})`;
  } catch (e) {
    return `ERR ${e.message}`;
  }
}

(async () => {
  console.log('=== live_audio_rooms ===');
  const rooms = await rest(
    '/rest/v1/live_audio_rooms?select=PublicId,Status,Title,CoverImageUrl,HostCreatorId,StartedAt&order=StartedAt.desc&limit=10',
  );
  console.log('status', rooms.status);
  console.log(JSON.stringify(rooms.json, null, 1) || rooms.text);

  console.log('\n=== profiles (avatar_url coverage) ===');
  const profiles = await rest('/rest/v1/profiles?select=id,display_name,avatar_url&limit=50');
  const rows = Array.isArray(profiles.json) ? profiles.json : [];
  const withAvatar = rows.filter((p) => p.avatar_url && String(p.avatar_url).trim());
  console.log('status', profiles.status, 'rows', rows.length, 'with avatar_url', withAvatar.length);
  console.log('sample avatar urls:');
  withAvatar.slice(0, 6).forEach((p) => console.log('  ', p.display_name, '->', p.avatar_url));
  const empty = rows.filter((p) => !p.avatar_url || !String(p.avatar_url).trim());
  console.log('rows with EMPTY avatar_url:', empty.length, empty.slice(0, 5).map((p) => p.display_name));

  console.log('\n=== live_room_members (stage) ===');
  const members = await rest(
    '/rest/v1/live_room_members?select=RoomId,UserId,Role,IsMuted,LeftAt&limit=20',
  );
  console.log('status', members.status);
  console.log(JSON.stringify(members.json, null, 1) || members.text);

  console.log('\n=== image URL reachability ===');
  for (const r of rooms.json || []) {
    if (r.CoverImageUrl) console.log('  cover', r.PublicId, r.CoverImageUrl, '->', await head(r.CoverImageUrl));
    else console.log('  cover', r.PublicId, 'EMPTY (falls back to default gradient)');
  }
  for (const p of withAvatar.slice(0, 6)) {
    console.log('  avatar', p.display_name, '->', await head(p.avatar_url));
  }

  console.log('\n=== Midvash API (what the app calls) ===');
  for (const u of [
    'https://api.midvash.com/kjv/John/3/16',
    'https://api.midvash.com/api/bible/kjv/John/3/16',
    'https://api.midvash.com/bible/kjv/John/3/16',
  ]) {
    try {
      const r = await fetch(u, { headers: { Accept: 'application/json' } });
      const t = (await r.text()).slice(0, 300);
      console.log(' ', u, '->', r.status, t.replace(/\n/g, ' '));
    } catch (e) {
      console.log(' ', u, 'ERR', e.message);
    }
  }
})();

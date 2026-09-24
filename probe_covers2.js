// List files INSIDE a covers folder and fetch a real public object URL.
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const SUP = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ANON = sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1];
const H = { apikey: ANON, Authorization: `Bearer ${ANON}`, 'Content-Type': 'application/json' };
(async () => {
  const top = await (await fetch(`${SUP}/storage/v1/object/list/covers`, {
    method: 'POST', headers: H, body: JSON.stringify({ prefix: '', limit: 10 }),
  })).json();
  console.log('folders:', top.map((o) => o.name).join(', '));
  for (const folder of top) {
    const name = typeof folder === 'string' ? folder : folder.name;
    const files = await (await fetch(`${SUP}/storage/v1/object/list/covers`, {
      method: 'POST', headers: H, body: JSON.stringify({ prefix: name + '/', limit: 10 }),
    })).json();
    console.log(`\nfolder ${name}:`, JSON.stringify(files).slice(0, 400));
    if (Array.isArray(files)) {
      for (const f of files.slice(0, 3)) {
        const key = typeof f === 'string' ? name + '/' + f : f.name;
        const url = `${SUP}/storage/v1/object/public/covers/${key}`;
        const img = await fetch(url, { headers: { Range: 'bytes=0-64' } });
        console.log('  fetch', img.status, url);
      }
    }
  }
  // What the room's CoverImageUrl actually looks like:
  const rooms = await (await fetch(`${SUP}/rest/v1/live_audio_rooms?select=CoverImageUrl&not.is.CoverImageUrl=null&limit=3`, { headers: { apikey: ANON, Authorization: `Bearer ${ANON}` } })).json();
  for (const r of rooms) {
    const img = await fetch(r.CoverImageUrl, { headers: { Range: 'bytes=0-64' } });
    console.log('\nstored CoverImageUrl:', r.CoverImageUrl, '-> fetch', img.status);
  }
})();

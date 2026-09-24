// Correct paths: storage list returns names RELATIVE to prefix.
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const SUP = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ANON = sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1];
const H = { apikey: ANON, Authorization: `Bearer ${ANON}`, 'Content-Type': 'application/json' };
(async () => {
  // 1. Stored CoverImageUrls on rooms + fetch each
  const rooms = await (await fetch(`${SUP}/rest/v1/live_audio_rooms?select=Title,CoverImageUrl&CoverImageUrl=not.is.null&limit=5`, { headers: H })).json();
  if (Array.isArray(rooms)) {
    for (const r of rooms) {
      const img = await fetch(r.CoverImageUrl, { headers: { Range: 'bytes=0-64' } });
      console.log(`room "${r.Title}": ${img.status} ${r.CoverImageUrl}`);
    }
  } else console.log('rooms query failed:', JSON.stringify(rooms).slice(0, 200));

  // 2. Bucket public flag (via storage list of root works only if readable; check endpoint meta)
  const b = await fetch(`${SUP}/storage/v1/bucket/covers`, { headers: { apikey: ANON, Authorization: `Bearer ${ANON}` } });
  console.log('\nbucket info status:', b.status, (await b.text()).slice(0, 300));

  // 3. Newest real file with full path
  const top = await (await fetch(`${SUP}/storage/v1/object/list/covers`, { method: 'POST', headers: H, body: JSON.stringify({ prefix: '', limit: 10 }) })).json();
  for (const folder of top) {
    const files = await (await fetch(`${SUP}/storage/v1/object/list/covers`, { method: 'POST', headers: H, body: JSON.stringify({ prefix: folder.name + '/', limit: 5 }) })).json();
    for (const f of (Array.isArray(files) ? files : []).slice(0, 2)) {
      const key = `${folder.name}/${f.name}`;
      const url = `${SUP}/storage/v1/object/public/covers/${key}`;
      const img = await fetch(url, { headers: { Range: 'bytes=0-64' } });
      console.log(`object ${key} (ver=${f.version ? 'real' : 'NULL'}): ${img.status}`);
      if (img.status !== 200 && img.status !== 206) console.log('   body:', (await img.text()).slice(0, 200));
    }
  }
})();

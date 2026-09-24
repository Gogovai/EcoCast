// Flutter web fetches image BYTES (XHR) → CORS must allow the app origin.
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const SUP = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ORIGIN = 'https://ecocast.vercel.app';

async function check(label, url) {
  try {
    const r = await fetch(url, { headers: { Origin: ORIGIN, Range: 'bytes=0-64' } });
    console.log(`${label}: status=${r.status} ACAO=${r.headers.get('access-control-allow-origin')} ACAC=${r.headers.get('access-control-allow-credentials')} type=${r.headers.get('content-type')}`);
  } catch (e) { console.log(`${label}: ERROR ${e.message}`); }
}

(async () => {
  // lh3 Google avatar (from profiles)
  await check('lh3 google avatar ', 'https://lh3.googleusercontent.com/a/ACg8ocLMOfiCZ3Ds9draorLgq74CtBCF78BsH5u6hsBzUAf6NXr_Gw=s96-c');
  // Supabase cover (stored room CoverImageUrl)
  const rooms = await (await fetch(`${SUP}/rest/v1/live_audio_rooms?select=CoverImageUrl&CoverImageUrl=not.is.null&limit=1`, { headers: { apikey: sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1], Authorization: `Bearer ${sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1]}` } })).json();
  if (Array.isArray(rooms) && rooms[0]) await check('supabase cover     ', rooms[0].CoverImageUrl);
  // Unsplash fallback id URL
  await check('unsplash           ', 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=88&h=88&fit=crop');
})();

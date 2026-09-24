// Definitive wire test: what does a joined subscriber receive from
// (A) an app-style REST POST /realtime/v1/api/broadcast (the path every
//     scripture broadcast takes: fresh channel → canPush=false → REST)
// (B) a normal websocket broadcast push from another client
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const SUP = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ANON = sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1];
const SUBTOPIC = 'scripture:wire-probe-' + Date.now();
const WSTOPIC = 'realtime:' + SUBTOPIC; // client prepends realtime: on join
const WS = SUP.replace('https://', 'wss://') + '/realtime/v1/websocket?vsn=1.0.0&apikey=' + encodeURIComponent(ANON);

const payloadFromApp = {
  version: 'KJV', book: 'John', chapter: 3, verseStart: 16, verseEnd: 17,
  reference: 'John 3:16-17', fullText: 'For God so loved the world...',
  verses: [
    { book: 'John', chapter: 3, verse: 16, text: 'For God so loved the world, that he gave his only begotten Son.' },
    { book: 'John', chapter: 3, verse: 17, text: 'For God sent not his Son into the world to condemn the world.' },
  ],
};

const received = [];
const ws = new WebSocket(WS);
let joined = false;

ws.onmessage = (ev) => {
  const m = JSON.parse(ev.data);
  if (m.event === 'phx_reply' && m.ref === '1') {
    if (m.payload.status === 'ok') { joined = true; console.log('JOIN ok'); phaseA(); }
    else { console.log('JOIN failed:', JSON.stringify(m.payload)); process.exit(1); }
    return;
  }
  if (m.event === 'phx_reply') return; // acks
  received.push(m);
  console.log('RECV event=%s payload=%s', m.event, JSON.stringify(m.payload).slice(0, 500));
};
ws.onopen = () => ws.send(JSON.stringify({ topic: WSTOPIC, event: 'phx_join', payload: { access_token: ANON }, ref: '1', join_ref: '1' }));

setTimeout(() => { console.log('JOIN timeout'); process.exit(1); }, 10000);

async function phaseA() {
  await sleep(300);
  // (A) REST fallback — exactly realtime_client's _broadcastBody shape
  const body = { messages: [{ topic: SUBTOPIC, event: 'scripture_shared', payload: { ...payloadFromApp, type: 'broadcast', event: 'scripture_shared' } }] };
  const r = await fetch(`${SUP}/realtime/v1/api/broadcast`, {
    method: 'POST',
    headers: { apikey: ANON, Authorization: `Bearer ${ANON}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  console.log('REST send status:', r.status, (await r.text()).slice(0, 200));
  await sleep(1500);
  console.log('after REST: received %d messages', received.length);

  // (B) websocket push (another joined client)
  ws.send(JSON.stringify({ topic: WSTOPIC, event: 'broadcast', ref: '2', join_ref: '1', payload: { type: 'broadcast', event: 'scripture_shared', payload: payloadFromApp } }));
  await sleep(1500);
  console.log('after WS: received %d messages total', received.length);

  for (const m of received) {
    const inner = m.payload && m.payload.payload;
    const keys = inner && typeof inner === 'object' && !Array.isArray(inner) ? Object.keys(inner) : null;
    console.log(' summary: eventType=%s innerKeys=%s verses=%s',
      m.payload && m.payload.event,
      keys ? keys.join(',') : typeof inner,
      inner && Array.isArray(inner.verses) ? 'LIST(' + inner.verses.length + ')' : String(inner && inner.verses));
  }
  try { ws.close(); } catch {}
  process.exit(0);
}
function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }

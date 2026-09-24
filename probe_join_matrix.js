// Join matrix: can anything join a `scripture:` topic like the app does?
// Uses the same vsn the Dart realtime_client uses (discovered via grep, see below).
const fs = require('fs');
const sh = fs.readFileSync('flutter/build.sh', 'utf8');
const SUP = sh.match(/--dart-define=SUPABASE_URL="?([^"\s]+)"?/)[1];
const ANON = sh.match(/--dart-define=SUPABASE_ANON_KEY="?([^"\s]+)"?/)[1];
const VSN = process.env.VSN || '1.0.0';
const WS = SUP.replace('https://', 'wss://') + `/realtime/v1/websocket?vsn=${VSN}&apikey=${encodeURIComponent(ANON)}`;

function tryJoin(label, topic, joinPayload) {
  return new Promise((resolve) => {
    const ws = new WebSocket(WS);
    const out = { label, result: null, events: [] };
    const timer = setTimeout(() => { out.result = out.result || 'timeout'; try { ws.close(); } catch {} resolve(out); }, 8000);
    ws.onopen = () => ws.send(JSON.stringify({ topic, event: 'phx_join', payload: joinPayload, ref: '1', join_ref: '1' }));
    ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      out.events.push({ event: m.event, payload: m.payload });
      if (m.event === 'phx_reply' && m.ref === '1') {
        out.result = m.payload.status;
        out.detail = m.payload;
        // if joined, send a broadcast and wait briefly for delivery
        if (m.payload.status === 'ok') {
          ws.send(JSON.stringify({
            topic, event: 'broadcast', ref: '2', join_ref: '1',
            payload: { type: 'broadcast', event: 'probe', payload: { hello: 'world' } },
          }));
          setTimeout(() => { clearTimeout(timer); try { ws.close(); } catch {} resolve(out); }, 1200);
        } else {
          clearTimeout(timer); try { ws.close(); } catch {} resolve(out);
        }
      } else if (m.event === 'broadcast') {
        out.gotBroadcast = JSON.stringify(m.payload).slice(0, 200);
      }
    };
    ws.onerror = () => { out.result = out.result || 'ws-error'; clearTimeout(timer); resolve(out); };
  });
}

(async () => {
  console.log('endpoint:', WS.slice(0, 90));
  // The Dart client prepends 'realtime:' when joining (RealtimeChannel('realtime:$topic')).
  const cases = [
    ['realtime:scripture:123 public+anon-token', 'realtime:scripture:123', { access_token: ANON }],
    ['realtime:scripture:123 public+empty', 'realtime:scripture:123', {}],
    ['realtime:stack-check public (control)', 'realtime:stack-check', { access_token: ANON }],
  ];
  for (const [label, topic, payload] of cases) {
    const r = await tryJoin(label, topic, payload);
    console.log(`\n${label}\n  join=${r.result} detail=${JSON.stringify(r.detail?.response || {}).slice(0, 200)}`);
    if (r.gotBroadcast) console.log('  broadcast delivered:', r.gotBroadcast);
    if (r.events.length > 1) console.log('  other events:', JSON.stringify(r.events.slice(1)).slice(0, 300));
  }
  process.exit(0);
})();

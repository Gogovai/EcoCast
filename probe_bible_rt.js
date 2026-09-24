// Round-trip probe: send the app's exact `scripture_shared` broadcast payload
// over Supabase Realtime and print verbatim what a second socket receives.
// Read-only w.r.t. the database (realtime broadcast only, no rows touched).
const fs = require('fs');
const path = require('path');

const REF = 'rxhtbajuimtfnjbqhfji';
const BASE = `https://${REF}.supabase.co`;
const anon = (fs.readFileSync(path.join(__dirname, 'flutter', 'build.sh'), 'utf8').match(
  /--dart-define=SUPABASE_ANON_KEY="([^"]*)"/,
) || [])[1];

const payload = {
  version: 'kjv',
  book: 'John',
  chapter: 3,
  verseStart: 16,
  verseEnd: 16,
  reference: 'John 3:16',
  fullText:
    'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
  verses: [
    { book: 'John', chapter: 3, verse: 16, text: payloadText() },
  ],
};
function payloadText() {
  return 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.';
}

const url = `${BASE.replace('https', 'wss')}/realtime/v1/websocket?apikey=${anon}&vsn=1.0.0`;

function connect(name) {
  const ws = new WebSocket(url);
  const messages = [];
  ws.addEventListener('message', (ev) => {
    let m;
    try { m = JSON.parse(ev.data); } catch { return; }
    messages.push(m);
  });
  return { ws, messages, name };
}

function join(ws, topic, ref) {
  ws.send(JSON.stringify({ topic, event: 'phx_join', payload: {}, ref: String(ref) }));
}

(async () => {
  const sender = connect('sender');
  const receiver = connect('receiver');
  const topic = 'scripture:999'; // throwaway topic, no app state

  await new Promise((res, rej) => {
    const t = setTimeout(() => rej(new Error('open timeout')), 15000);
    let n = 0;
    for (const c of [sender, receiver]) {
      c.ws.addEventListener('open', () => { if (++n === 2) { clearTimeout(t); res(); } });
    }
  });

  join(sender.ws, topic, 1);
  join(receiver.ws, topic, 2);
  await new Promise((r) => setTimeout(r, 1500));

  const raw = JSON.stringify({
    topic,
    event: 'broadcast',
    payload: { event: 'scripture_shared', payload },
    ref: '3',
  });
  console.log('sent bytes:', raw.length);
  sender.ws.send(raw);

  await new Promise((r) => setTimeout(r, 2500));

  for (const c of [sender, receiver]) {
    const bc = c.messages.filter((m) => m.event === 'broadcast');
    console.log(`\n--- ${c.name} received ${bc.length} broadcast message(s) ---`);
    for (const m of bc) {
      console.log(JSON.stringify(m.payload).slice(0, 900));
      const p = m.payload && m.payload.payload;
      if (p && p.verses) {
        console.log('verse text length received:', (p.verses[0] && p.verses[0].text || '').length);
      }
    }
    const replies = c.messages.filter((m) => m.event === 'phx_reply');
    replies.forEach((m) => console.log(`${c.name} phx_reply ref=${m.ref}:`, JSON.stringify(m.payload).slice(0, 200)));
  }

  sender.ws.close();
  receiver.ws.close();
  process.exit(0);
})();

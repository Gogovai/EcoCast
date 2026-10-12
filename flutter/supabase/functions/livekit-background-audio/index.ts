import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const publisherUrl = (Deno.env.get('ECOCAST_AUDIO_SERVICE_URL') ?? '').replace(/\/$/, '');
const publisherSecret = Deno.env.get('ECOCAST_AUDIO_SERVICE_SECRET') ?? '';
const admin = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
      'Access-Control-Allow-Methods': 'POST, OPTIONS',
    },
  });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return respond(200, { ok: true });
  if (req.method !== 'POST') return respond(405, { error: 'Method not allowed' });
  if (!publisherUrl || !publisherSecret) {
    return respond(503, { error: 'Background audio publisher is not configured' });
  }

  const header = req.headers.get('Authorization') ?? '';
  const jwt = header.startsWith('Bearer ') ? header.slice(7) : '';
  if (!jwt) return respond(401, { error: 'Authentication required' });
  const userClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { auth: { persistSession: false, autoRefreshToken: false }, global: { headers: { Authorization: `Bearer ${jwt}` } } },
  );
  const { data: auth, error: authError } = await userClient.auth.getUser();
  if (authError || !auth.user) return respond(401, { error: 'Invalid session' });

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return respond(400, { error: 'Invalid JSON body' }); }
  const roomId = String(body.room_id ?? '');
  const url = body.url == null ? null : String(body.url);
  const volume = Number(body.volume ?? 0.35);
  const playing = body.playing === true;
  if (!roomId || !Number.isFinite(volume) || volume < 0 || volume > 1) {
    return respond(400, { error: 'Invalid room_id or volume' });
  }
  if (playing && (!url || !url.startsWith('https://'))) {
    return respond(400, { error: 'An HTTPS audio URL is required' });
  }

  const { data: room, error: roomError } = await admin
    .from('live_audio_rooms').select('"HostCreatorId","Status"').eq('"Id"', roomId).maybeSingle();
  if (roomError || !room) return respond(404, { error: 'Room not found' });
  let authorized = room['HostCreatorId'] === auth.user.id;
  if (!authorized) {
    const { data: member } = await admin.from('live_room_members')
      .select('"Role"').eq('RoomId', roomId).eq('UserId', auth.user.id)
      .is('"LeftAt"', null).maybeSingle();
    authorized = member?.['Role'] === 'co_host';
  }
  if (!authorized) return respond(403, { error: 'Only the host or co-host can control room audio' });
  if (playing && room['Status'] !== 'live') {
    return respond(409, { error: 'Background audio can only be started in a live room' });
  }

  try {
    const upstream = await fetch(`${publisherUrl}/rooms/${encodeURIComponent(roomId)}/background-audio`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-EcoCast-Audio-Secret': publisherSecret },
      body: JSON.stringify({ url, volume, playing }),
      signal: AbortSignal.timeout(12000),
    });
    const result = await upstream.json().catch(() => ({}));
    if (!upstream.ok) return respond(502, { error: 'Background audio publisher could not apply the change' });
    return respond(200, { status: result.status ?? (playing ? 'playing' : 'stopped') });
  } catch (error) {
    console.error('Background audio publisher request failed', error);
    return respond(502, { error: 'Background audio publisher is unreachable' });
  }
});

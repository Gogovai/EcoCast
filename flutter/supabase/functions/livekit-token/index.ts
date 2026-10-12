// ============================================================================
// EcoCast · livekit-token Edge Function
// ----------------------------------------------------------------------------
// Mints a LiveKit access token for the signed-in user so the Flutter app can
// join a live voice room. The client never holds LiveKit secrets — it only
// sends its Supabase JWT plus the room name.
//
// POST  { roomName: string, canPublish?: boolean }
//       Authorization: Bearer <Supabase JWT>
// 200 → { token, url }
// 401 → not authenticated
// 403 → room not found / caller not allowed to publish
//
// Environment secrets (set via `supabase secrets set`):
//   LIVEKIT_API_KEY      — LiveKit Cloud / self-hosted API key
//   LIVEKIT_API_SECRET   — LiveKit Cloud / self-hosted API secret
//   LIVEKIT_URL          — wss://<project>.livekit.cloud (returned to client)
// ============================================================================

import { AccessToken } from 'npm:livekit-server-sdk@2.10.1';
import { TrackSource } from 'npm:@livekit/protocol';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const livekitUrl = Deno.env.get('LIVEKIT_URL') ?? '';
const livekitApiKey = Deno.env.get('LIVEKIT_API_KEY') ?? '';
const livekitApiSecret = Deno.env.get('LIVEKIT_API_SECRET') ?? '';

const serviceClient = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

// Resolves the signed-in user from the client JWT.
async function userFromToken(token: string | null) {
  if (!token) return null;
  const client = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: `Bearer ${token}` } },
    },
  );
  const { data, error } = await client.auth.getUser();
  return error ? null : data.user;
}

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      // The Flutter web app runs on a different origin (e.g. localhost:8080
      // or the deployed site), so the function must answer CORS preflights
      // and add the allow-origin header on every response.
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
      'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    },
  });
}

// Whether the caller may publish audio in the room: the room's owner (host),
// a co-host, or an approved speaker. Listeners may subscribe (hear) but never
// publish. The owner is always allowed even if the host member row is missing
// (e.g. rooms created before the host-member insert landed).
async function mayPublish(roomName: string, userId: string): Promise<boolean> {
  const { data: room } = await serviceClient
    .from('live_audio_rooms')
    .select('"HostCreatorId"')
    .eq('Id', roomName)
    .maybeSingle();
  if (room?.['HostCreatorId'] === userId) return true;

  const { data, error } = await serviceClient
    .from('live_room_members')
    .select('"Role"')
    .eq('RoomId', roomName)
    .eq('UserId', userId)
    .is('LeftAt', null)
    .maybeSingle();
  if (error) return false;
  const role = data?.['Role'] as string | undefined;
  return role === 'co_host' || role === 'speaker';
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      status: 200,
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers':
          'authorization, x-client-info, apikey, content-type',
        'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
      },
    });
  }

  if (!livekitApiKey || !livekitApiSecret || !livekitUrl) {
    return json(500, { error: 'LiveKit is not configured on the server' });
  }

  const authHeader = req.headers.get('Authorization') ?? '';
  const user = await userFromToken(
    authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null,
  );
  if (!user) return json(401, { error: 'Invalid or missing session' });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: 'Invalid JSON body' });
  }
  const roomName = String(body.roomName ?? '');
  const requestedPublish = body.canPublish === true;

  if (!roomName) return json(400, { error: 'roomName is required' });

  // Validate the room exists (roomName is the live_audio_rooms "Id" uuid).
  const { data: room, error: roomError } = await serviceClient
    .from('live_audio_rooms')
    .select('"Id","Status","HostCreatorId"')
    .eq('Id', roomName)
    .maybeSingle();
  if (roomError || !room) return json(403, { error: 'Room not found' });
  if (room['Status'] !== 'live') return json(403, { error: 'Room is not live' });

  const isHost = room['HostCreatorId'] === user.id;
  let memberRole: string | null = null;
  if (!isHost) {
    // Recheck membership at token mint time so a direct function call cannot
    // bypass the room's membership gate.
    const { data: membership, error: membershipError } = await serviceClient
      .from('live_room_members')
      .select('"Role"')
      .eq('RoomId', roomName)
      .eq('UserId', user.id)
      .is('LeftAt', null)
      .maybeSingle();
    if (membershipError || !membership) {
      return json(403, { error: 'Join this live room before requesting an audio token' });
    }
    memberRole = typeof membership['Role'] === 'string' ? membership['Role'] : null;
  }

  const roleCanPublish = isHost || memberRole === 'co_host' || memberRole === 'speaker';
  const canPublish = requestedPublish && roleCanPublish;
  if (requestedPublish && !canPublish) {
    return json(403, { error: 'You are not allowed to publish in this room' });
  }

  // Identity metadata for the audience HUD (display name + avatar).
  const { data: profile } = await serviceClient
    .from('users')
    .select('full_name, avatar_url')
    .eq('id', user.id)
    .maybeSingle();

  const at = new AccessToken(livekitApiKey, livekitApiSecret, {
    identity: user.id,
    name: (profile?.full_name as string) || 'Listener',
    metadata: JSON.stringify({
      avatar: profile?.avatar_url ?? '',
      role: canPublish ? 'speaker' : 'listener',
    }),
    ttl: '6h',
  });
  at.addGrant({
    roomJoin: true,
    room: roomName,
    canPublish,
    canSubscribe: true,
    canPublishData: canPublish,
    // EcoCast rooms are audio-only; never grant camera or screen publishing.
    canPublishSources: canPublish ? [TrackSource.MICROPHONE] : [],
  });

  const token = await at.toJwt();
  return json(200, { token, url: livekitUrl });
});

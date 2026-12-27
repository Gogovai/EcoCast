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
import { SignJWT, decodeJwt } from 'npm:jose@5';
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
  if (error && (!error.status || error.status >= 500 || error.status === 429)) {
    return 'unavailable' as const;
  }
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

// LiveKit revokes tokens issued before a participant's permission update and
// uses the JWT `nbf` claim to decide whether a credential predates that
// revocation. The SDK (2.10.x) pins `nbf` to 0 (the Unix epoch), so every
// freshly minted token looks older than any permission change and is rejected
// with "invalid token: revoked" after a promote/mute/leave-stage sync. It also
// omits `jti`, so two mints in the same second are byte-identical and a retry
// reuses the revoked token. Re-sign the same claims with the issuance time in
// `nbf` (matching SDK 2.15.4+ behavior) and a unique `jti`.
async function withUniqueJti(token: string, apiSecret: string) {
  const payload = decodeJwt(token);
  const issuedAt = Math.floor(Date.now() / 1000);
  return await new SignJWT(payload)
    .setProtectedHeader({ alg: 'HS256' })
    .setNotBefore(issuedAt)
    .setJti(crypto.randomUUID())
    .sign(new TextEncoder().encode(apiSecret));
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
  if (user === 'unavailable') return json(503, { error: 'Temporarily unavailable' });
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
    .select('"Id","Status","HostCreatorId","IsLocked","FollowersOnly"')
    .eq('Id', roomName)
    .maybeSingle();
  if (roomError) return json(503, { error: 'Could not verify room access' });
  if (!room) return json(403, { error: 'Room not found' });
  if (room['Status'] !== 'live') return json(403, { error: 'Room is not live' });

  const isHost = room['HostCreatorId'] === user.id;
  if (!isHost && room['IsLocked'] === true) {
    return json(403, { error: 'This live room is locked' });
  }
  if (!isHost && room['FollowersOnly'] === true) {
    const { data: follow, error: followError } = await serviceClient
      .from('user_follows')
      .select('follower_id')
      .eq('follower_id', user.id)
      .eq('following_id', room['HostCreatorId'])
      .maybeSingle();
    if (followError) {
      return json(503, { error: 'Could not verify follower-only room access' });
    }
    if (!follow) {
      return json(403, { error: 'Follow the host to join this live room' });
    }
  }
  let memberRole: string | null = null;
  let memberMuted = false;
  if (!isHost) {
    const { data: ban, error: banError } = await serviceClient
      .from('live_room_bans')
      .select('room_id')
      .eq('room_id', roomName)
      .eq('user_id', user.id)
      .maybeSingle();
    if (banError) {
      return json(503, { error: 'Could not verify room access' });
    }
    if (ban) return json(403, { error: 'You are banned from this live room' });

    // Recheck membership at token mint time so a direct function call cannot
    // bypass the room's membership gate.
    const { data: membership, error: membershipError } = await serviceClient
      .from('live_room_members')
      .select('"Role","IsMuted","IsForceMuted"')
      .eq('RoomId', roomName)
      .eq('UserId', user.id)
      .is('LeftAt', null)
      .order('JoinedAt', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (membershipError) return json(503, { error: 'Could not verify membership' });
    if (!membership) {
      return json(403, { error: 'Join this live room before requesting an audio token' });
    }
    memberRole = typeof membership['Role'] === 'string' ? membership['Role'] : null;
    memberMuted = membership['IsMuted'] === true || membership['IsForceMuted'] === true;
  }

  const roleCanPublish = isHost ||
    ((memberRole === 'co_host' || memberRole === 'speaker') && !memberMuted);
  const canPublish = requestedPublish && roleCanPublish;
  if (requestedPublish && !canPublish) {
    return json(403, { error: 'You are not allowed to publish in this room' });
  }

  // Identity metadata for the audience HUD (display name + avatar).
  const { data: profile } = await serviceClient
    .from('users')
    .select('full_name, avatar_url')
    .eq('id', user.id)
    // Cosmetic data must not hold up audio admission during a traffic spike.
    .abortSignal(AbortSignal.timeout(900))
    .maybeSingle();

  const at = new AccessToken(livekitApiKey, livekitApiSecret, {
    identity: user.id,
    name: (profile?.full_name as string) || 'Listener',
    metadata: JSON.stringify({
      avatar: profile?.avatar_url ?? '',
      role: canPublish ? 'speaker' : 'listener',
    }),
    ttl: '30m',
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

  const token = await withUniqueJti(await at.toJwt(), livekitApiSecret);
  return json(200, { token, url: livekitUrl });
});

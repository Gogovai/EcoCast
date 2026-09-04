// ============================================================================
// EcoCast · push-notify Edge Function
// ----------------------------------------------------------------------------
// Sends a push notification to every device token a user has registered in
// the `push_tokens` table (written by the Flutter app on sign-in / token
// refresh via the register_push_token / unregister_push_token RPCs).
//
// Request (service-role secured; call from the app only through a trusted
// trigger or admin path — never expose this to clients):
//   POST { user_id, type, channel, title, body, data? }
//
// Preference filtering happens HERE as well as in SQL (notify_user): before
// sending, the recipient's `settings` row is checked for push_enabled plus
// the per-type preference column — a user who turned "Live alerts" off never
// receives a live push, matching what they see in the in-app feed.
//
// Delivery:
//   • android / web tokens → Firebase Cloud Messaging HTTP v1 API
//     (env FCM_SERVER_KEY, the legacy API key — no service-account JWT
//     ceremony required for v1's `https://fcm.googleapis.com/fcm/send`).
//   • ios tokens → Apple Push Notification service via APNs HTTP/2 with an
//     ES256 provider-token JWT signed by the .p8 auth key. Requires env
//     APNS_KEY_ID / APNS_TEAM_ID / APNS_AUTH_KEY (p8) / APNS_BUNDLE_ID and
//     optionally APNS_SANDBOX=true for the development environment. The .p8
//     private key is a project secret — never committed to Git or embedded
//     in Flutter source.
//
// Secrets: FCM_SERVER_KEY (required for Android), APNS_* (required for
// iOS), and PUSH_NOTIFY_SECRET — a dedicated, limited-scope credential
// used by the database push-delivery trigger (fn_notify_push) so the DB
// never needs to hold the service-role key. The service-role key is still
// accepted for admin/manual paths.
// ============================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const serviceClient = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

const fcmServerKey = Deno.env.get('FCM_SERVER_KEY') ?? '';

// Notification type → settings preference column (mirrors notify_user in SQL).
const TYPE_PREFERENCE: Record<string, string> = {
  follow: 'new_follower_alerts',
  like: 'comment_alerts',
  comment: 'comment_alerts',
  reply: 'reply_alerts',
  mention: 'mention_alerts',
  newEpisode: 'new_episode_alerts',
  newPodcast: 'creator_upload_alerts',
  live: 'live_alerts',
  stageInvite: 'live_alerts',
  stageApproved: 'live_alerts',
  stageRejected: 'live_alerts',
  coHost: 'live_alerts',
  gift: 'gift_alerts',
  coins: 'transaction_alerts',
  withdrawal: 'withdrawal_alerts',
  withdrawalApproved: 'withdrawal_alerts',
  withdrawalRejected: 'withdrawal_alerts',
  paymentFailed: 'transaction_alerts',
  refund: 'transaction_alerts',
  verification: 'verification_alerts',
  verificationRejected: 'verification_alerts',
  milestone: 'system_announcements',
  trending: 'creator_upload_alerts',
  passwordChanged: 'system_announcements',
  emailChanged: 'system_announcements',
  loginDetected: 'system_announcements',
  newDevice: 'system_announcements',
  sessionRevoked: 'system_announcements',
  twoFactorEnabled: 'system_announcements',
  system: 'system_announcements',
  maintenance: 'system_announcements',
  termsUpdated: 'system_announcements',
  communityWarning: 'system_announcements',
  accountNotice: 'system_announcements',
};

async function sendFcm(token: string, title: string, body: string, data: Record<string, string>) {
  const response = await fetch('https://fcm.googleapis.com/fcm/send', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `key=${fcmServerKey}`,
    },
    body: JSON.stringify({
      to: token,
      notification: { title, body, sound: 'default', priority: 'high' },
      data,
    }),
  });
  return response.ok ? { ok: true } : { ok: false, status: response.status };
}

// ════════════════════════════════════════════════════════════════════════
// APNs (iOS) — HTTP/2 + ES256 provider-token JWT.
//
// The APNs auth key (.p8, PKCS#8) signs a short-lived ES256 JWT with the
// standard WebCrypto ECDSA implementation — no external signing library.
// WebCrypto returns raw r||s (IEEE P1363), which APNs/JWT ES256 expects as
// DER (SEQUENCE of two INTEGERs), so the raw signature is re-encoded.
//
// Env (set via `supabase secrets set`, never committed):
//   APNS_KEY_ID      — 10-char key id from the Apple Developer portal
//   APNS_TEAM_ID     — 10-char team id
//   APNS_AUTH_KEY    — contents of the .p8 file (PEM, PKCS#8)
//   APNS_BUNDLE_ID   — com.ecocast.ecocast
//   APNS_SANDBOX     — 'true' to use api.sandbox.push.apple.com
// ════════════════════════════════════════════════════════════════════════
const apnsKeyId = Deno.env.get('APNS_KEY_ID') ?? '';
const apnsTeamId = Deno.env.get('APNS_TEAM_ID') ?? '';
const apnsAuthKey = Deno.env.get('APNS_AUTH_KEY') ?? '';
const apnsBundleId = Deno.env.get('APNS_BUNDLE_ID') ?? '';
const apnsSandbox = Deno.env.get('APNS_SANDBOX') === 'true';
const apnsConfigured =
  apnsKeyId !== '' && apnsTeamId !== '' && apnsAuthKey !== '' && apnsBundleId !== '';

function base64UrlEncode(bytes: Uint8Array): string {
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/// Strips PEM armor and base64-decodes the .p8 key bytes.
function pemToBytes(pem: string): Uint8Array {
  const base64 = pem
    .replace(/-----BEGIN [^-]+-----/, '')
    .replace(/-----END [^-]+-----/, '')
    .replace(/\s+/g, '');
  const bin = atob(base64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

/// DER length prefix for an INTEGER/SEQUENCE payload.
function derLength(len: number): number[] {
  if (len < 0x80) return [len];
  const bytes: number[] = [];
  let n = len;
  while (n > 0) {
    bytes.unshift(n & 0xff);
    n >>>= 8;
  }
  return [0x80 | bytes.length, ...bytes];
}

/// Converts a WebCrypto raw r||s ECDSA signature into DER SEQUENCE{INTEGER,INTEGER}.
function rawToDerSignature(sig: Uint8Array): Uint8Array {
  const half = sig.length / 2;
  const encInt = (n: Uint8Array): number[] => {
    let i = 0;
    while (i < n.length - 1 && n[i] === 0) i++; // strip leading zeros
    const body = Array.from(n.slice(i));
    if ((body[0] ?? 0) & 0x80) body.unshift(0); // keep positive
    return [0x02, ...derLength(body.length), ...body];
  };
  const rEnc = encInt(sig.slice(0, half));
  const sEnc = encInt(sig.slice(half));
  return new Uint8Array([
    0x30,
    ...derLength(rEnc.length + sEnc.length),
    ...rEnc,
    ...sEnc,
  ]);
}

/// Builds a fresh ES256 provider-token JWT (header.claims.signature).
async function apnsJwt(): Promise<string> {
  const enc = new TextEncoder();
  const header = base64UrlEncode(enc.encode(JSON.stringify({ alg: 'ES256', kid: apnsKeyId })));
  const claims = base64UrlEncode(
    enc.encode(JSON.stringify({ iss: apnsTeamId, iat: Math.floor(Date.now() / 1000) })),
  );
  const signingInput = `${header}.${claims}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToBytes(apnsAuthKey),
    { name: 'ECDSA', namedCurve: 'P-256' },
    false,
    ['sign'],
  );
  const raw = new Uint8Array(
    await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, enc.encode(signingInput)),
  );
  return `${signingInput}.${base64UrlEncode(rawToDerSignature(raw))}`;
}

/// Sends a push to a single iOS device via the APNs HTTP/2 endpoint.
async function sendApns(
  token: string,
  title: string,
  body: string,
  data: Record<string, string>,
) {
  if (!apnsConfigured) return { ok: false, status: 'apns-not-configured' };
  try {
    const jwt = await apnsJwt();
    const host = apnsSandbox ? 'api.sandbox.push.apple.com' : 'api.push.apple.com';
    const response = await fetch(`https://${host}/3/device/${encodeURIComponent(token)}`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${jwt}`,
        'apns-topic': apnsBundleId,
        'apns-push-type': 'alert',
        'apns-priority': '10',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        aps: {
          alert: { title, body },
          sound: 'default',
          'content-available': 1,
        },
        data,
      }),
    });
    return response.ok ? { ok: true } : { ok: false, status: response.status };
  } catch (err) {
    // Bad key format, unsupported algorithm, network failure… surface as a
    // per-device failure without breaking the rest of the delivery loop.
    return { ok: false, status: 'apns-error' };
  }
}

Deno.serve(async (req) => {
  // Service-side only: the endpoint is unauthenticated (webhook-style), so
  // it must reject anything without a trusted credential. Accepted:
  //   • PUSH_NOTIFY_SECRET — dedicated secret used by the push-delivery
  //     trigger (fn_notify_push) in the database.
  //   • SUPABASE_SERVICE_ROLE_KEY — for admin/manual invocation.
  // Never call this from client code directly.
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const pushSecret = Deno.env.get('PUSH_NOTIFY_SECRET') ?? '';
  const auth = req.headers.get('authorization') ?? '';
  const authorized =
    (serviceKey !== '' && auth === `Bearer ${serviceKey}`) ||
    (pushSecret !== '' && auth === `Bearer ${pushSecret}`);
  if (!authorized) {
    return Response.json({ error: 'Unauthorized' }, { status: 401 });
  }

  try {
    const body = await req.json();
    const { user_id, type, channel, title, body: message, data } = body as {
      user_id: string;
      type?: string;
      channel?: string;
      title: string;
      body: string;
      data?: Record<string, string>;
    };
    if (!user_id || !title || !message) {
      return Response.json({ error: 'user_id, title and body are required' }, { status: 400 });
    }

    // ── Preference filtering (server-side, matches notify_user) ──────────
    const prefColumn = type ? TYPE_PREFERENCE[type] : undefined;
    const { data: settings, error: settingsError } = await serviceClient
      .from('settings')
      .select(`push_enabled${prefColumn ? `,${prefColumn}` : ''}`)
      .eq('user_id', user_id)
      .maybeSingle();

    if (settingsError) {
      return Response.json({ error: settingsError.message }, { status: 500 });
    }
    // No settings row → default on. push_enabled off → no pushes at all.
    if (settings && settings.push_enabled === false) {
      return Response.json({ sent: 0, reason: 'push_disabled' });
    }
    if (prefColumn && settings && settings[prefColumn] === false) {
      return Response.json({ sent: 0, reason: 'type_pref_disabled' });
    }

    const { data: tokens, error } = await serviceClient
      .from('push_tokens')
      .select('token,platform')
      .eq('user_id', user_id);

    if (error) {
      return Response.json({ error: error.message }, { status: 500 });
    }
    if (!tokens || tokens.length === 0) {
      return Response.json({ sent: 0, reason: 'no_tokens' });
    }

    // Deep-link payload: channel + type drive the app's notification tap
    // routing; extra `data` carries ids (episode/room/withdrawal…).
    const payload: Record<string, string> = {
      channel: channel ?? 'general',
      type: type ?? 'system',
      ...(data ?? {}),
    };
    let sent = 0;
    const failures: string[] = [];
    for (const row of tokens) {
      const platform = row.platform as string;
      const result =
        platform === 'ios'
          ? await sendApns(row.token as string, title, message, payload)
          : await sendFcm(row.token as string, title, message, payload);
      if (result.ok) {
        sent++;
      } else {
        failures.push(result.status?.toString() ?? platform);
      }
    }

    return Response.json({ sent, failures }, { status: 200 });
  } catch (err) {
    return Response.json({ error: (err as Error).message }, { status: 400 });
  }
});

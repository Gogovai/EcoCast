import { AccessToken, RoomServiceClient } from "npm:livekit-server-sdk@2.10.1";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};
function reply(status: number, body: Record<string, unknown>) {
  // Provider details and storage configuration must never appear in client errors.
  const payload = status >= 400
    ? { ok: false, error: status === 401 ? "Sign in again." : status === 403
      ? "Only the host can control recording." : "Recording unavailable. Please try again." }
    : body;
  return new Response(JSON.stringify(payload), { status, headers: cors });
}
function recordingState(value: unknown): string {
  const states = ["EGRESS_STARTING", "EGRESS_ACTIVE", "EGRESS_ENDING",
    "EGRESS_COMPLETE", "EGRESS_FAILED", "EGRESS_ABORTED", "EGRESS_LIMIT_REACHED"];
  return typeof value === "number" ? states[value] ?? "unknown" : safeEgressCode(value);
}
function livekitHttpUrl(value: string) {
  return value.replace(/^wss:/i, "https:").replace(/^ws:/i, "http:").replace(/\/$/, "");
}
function egressIdFrom(value: unknown): string | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const record = value as Record<string, unknown>;
  for (const key of ["egress_id", "egressId", "egressID"]) {
    const id = record[key];
    if (typeof id === "string" && id.trim()) return id.trim();
  }
  for (const key of ["egress_info", "egressInfo", "data", "result"]) {
    const id = egressIdFrom(record[key]);
    if (id) return id;
  }
  return null;
}
function safeEgressCode(value: unknown): string {
  return typeof value === "string" && /^[A-Z0-9_]+$/i.test(value)
    ? value
    : "unknown";
}
async function egressRequest(path: string, body: Record<string, unknown>, baseUrl: string, key: string, secret: string) {
  const token = new AccessToken(key, secret, { identity: "ecocast-egress-control", ttl: "5m" });
  token.addGrant({ roomRecord: true });
  const jwt = await token.toJwt();
  const response = await fetch(`${baseUrl}/twirp/livekit.Egress/${path}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${jwt}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
    // Egress control RPCs should respond quickly; do not let a network stall
    // consume the Edge Function execution window and turn into a 40s 504.
    signal: AbortSignal.timeout(12000),
  });
  const text = await response.text();
  let data: Record<string, unknown> = {};
  try { data = JSON.parse(text); } catch { /* Twirp may return plain text errors. */ }
  if (!response.ok) {
    const code = safeEgressCode(data.code);
    console.error("[livekit-room-recording] Egress request failed", path, response.status, code);
    throw new Error(
      `LiveKit Egress ${path} failed (HTTP ${response.status}, ${code}). Check Egress service health and storage configuration.`,
    );
  }
  return data;
}

// Reads a single Egress job so a start request can detect a job that LiveKit
// accepted (it returned an ID) but that immediately failed, e.g. because the
// storage credentials were rejected.
async function listEgress(egressId: string, baseUrl: string, key: string, secret: string) {
  const data = await egressRequest("ListEgress", { egress_id: egressId }, baseUrl, key, secret);
  const items = Array.isArray(data.items) ? data.items as Record<string, unknown>[] : [];
  return items.find((entry) => entry.egress_id === egressId || entry.egressId === egressId) ?? null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed." });
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const livekitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
    const livekitKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
    const livekitSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
    const s3AccessKey = Deno.env.get("LIVEKIT_EGRESS_S3_ACCESS_KEY") ?? "";
    const s3Secret = Deno.env.get("LIVEKIT_EGRESS_S3_SECRET") ?? "";
    const s3Endpoint = Deno.env.get("LIVEKIT_EGRESS_S3_ENDPOINT") ?? "";
    const s3Region = Deno.env.get("LIVEKIT_EGRESS_S3_REGION") ?? "";
    const s3Bucket = Deno.env.get("LIVEKIT_EGRESS_S3_BUCKET") || "recording-drafts";
    // Supabase Storage S3 can also be authenticated with a session token
    // (`access_key` = project ref, `secret` = legacy anon JWT, `session_token` =
    // a signed JWT). This avoids long-lived S3 access keys that can be deleted
    // or rotated independently of this function. New-format publishable keys
    // are NOT valid here: Storage only accepts the legacy anon JWT as the
    // secret, so allow explicit overrides and reject non-JWT values.
    const s3Mode = Deno.env.get("LIVEKIT_EGRESS_S3_MODE") ?? "static";
    const isJwt = (value: string) => value.startsWith("eyJ") && value.split(".").length === 3;
    const s3SessionSecretEnv = Deno.env.get("LIVEKIT_EGRESS_S3_SESSION_SECRET") ?? "";
    const s3SessionTokenEnv = Deno.env.get("LIVEKIT_EGRESS_S3_SESSION_TOKEN") ?? "";
    const s3SessionSecret = isJwt(s3SessionSecretEnv) ? s3SessionSecretEnv : isJwt(anonKey) ? anonKey : "";
    const s3SessionToken = isJwt(s3SessionTokenEnv) ? s3SessionTokenEnv : isJwt(serviceKey) ? serviceKey : "";
    if (![supabaseUrl, anonKey, serviceKey, livekitUrl, livekitKey, livekitSecret].every(Boolean)) {
      return reply(503, { error: "LiveKit recording is not configured on the server." });
    }

    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) return reply(401, { error: "Authentication required." });
    const auth = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data: { user }, error: authError } = await auth.auth.getUser();
    if (authError || !user) return reply(401, { error: "Invalid session." });

    const body = await req.json();
    const action = body.action;
    const roomPublicId = Number(body.room_id);
    if (!Number.isSafeInteger(roomPublicId) || roomPublicId <= 0) return reply(400, { error: "Invalid room_id." });
    if (action !== "start" && action !== "stop" && action !== "end") {
      return reply(400, { error: "action must be start, stop, or end." });
    }

    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
    const { data: room, error: roomError } = await admin.from("live_audio_rooms")
      .select('"Id","PublicId","HostCreatorId","Status","RecordingMetadata"')
      .eq('PublicId', roomPublicId).maybeSingle();
    if (roomError || !room) return reply(404, { error: "Live room not found." });
    if (room["HostCreatorId"] !== user.id) return reply(403, { error: "Only the host can control room recording." });
    if (action === "start" && room["Status"] !== "live") return reply(409, { error: "Room is not live." });

    const metadata = (room["RecordingMetadata"] && typeof room["RecordingMetadata"] === "object")
      ? room["RecordingMetadata"] as Record<string, unknown> : {};
    const roomName = String(room["Id"]);
    const egressId = typeof metadata.egress_id === "string" ? metadata.egress_id : "";
    const storagePath = typeof metadata.egress_storage_path === "string" ? metadata.egress_storage_path : "";

    if (action === "end") {
      // Deleting the LiveKit room disconnects all listeners/speakers and stops
      // any remaining room-attached tracks after recording finalization was
      // attempted by the caller. Treat an already-deleted room as success.
      const roomService = new RoomServiceClient(livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
      try {
        await roomService.deleteRoom(roomName);
      } catch (error) {
        const message = String(error).toLowerCase();
        if (!message.includes("not found") && !message.includes("404") && !message.includes("does not exist")) {
          console.error(
            "[livekit-room-recording] DeleteRoom failed",
            error instanceof Error ? error.name : "unknown error",
          );
          throw error;
        }
      }
      return reply(200, { ok: true, ended: true });
    }

    if (action === "start") {
      // Never make a fresh private draft temporarily accessible through the
      // public audio bucket during a long-running LiveKit Egress recording.
      if (s3Bucket !== "recording-drafts") {
        return reply(503, {
          error: "Configure LIVEKIT_EGRESS_S3_BUCKET=recording-drafts before starting a recording.",
        });
      }
      if (s3Mode !== "static" && s3Mode !== "session") {
        return reply(503, {
          error: "LIVEKIT_EGRESS_S3_MODE must be static or session.",
        });
      }
      if (!s3Endpoint || !s3Region || (s3Mode !== "session" && (!s3AccessKey || !s3Secret))) {
        return reply(503, {
          error: "LiveKit Egress storage is not configured. Set LIVEKIT_EGRESS_S3_ENDPOINT and LIVEKIT_EGRESS_S3_REGION, plus either a static S3 key pair or LIVEKIT_EGRESS_S3_MODE=session.",
        });
      }
      if (s3Mode === "session" && (!s3SessionSecret || !s3SessionToken)) {
        return reply(503, {
          error: "Supabase S3 session authentication requires the legacy anon JWT (LIVEKIT_EGRESS_S3_SESSION_SECRET) and a signed JWT session token (LIVEKIT_EGRESS_S3_SESSION_TOKEN).",
        });
      }
      if (egressId && storagePath && metadata.egress_active === true) {
        const previous = await listEgress(egressId, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
        const status = recordingState(previous?.status);
        if (status === "EGRESS_ACTIVE") {
          return reply(200, { ok: true, already_recording: true });
        }
        // Preserve the existing path when an upload may still be recoverable.
        if (status !== "EGRESS_ABORTED" && status !== "EGRESS_FAILED") {
          return reply(409, { error: "Finish the previous recording first." });
        }
        const split = storagePath.lastIndexOf("/");
        const { data: files, error } = await admin.storage.from(s3Bucket)
          .list(storagePath.slice(0, split), { search: storagePath.slice(split + 1), limit: 1 });
        if (error || !files || files.length) return reply(409, { error: "Check the previous recording." });
      }
      const path = `${user.id}/live_${roomPublicId}_${Date.now()}.mp3`;
      const projectRef = new URL(supabaseUrl).hostname.split(".")[0];
      const s3Credentials = s3Mode === "session"
        ? {
            access_key: projectRef,
            secret: s3SessionSecret,
            session_token: s3SessionToken,
          }
        : {
            access_key: s3AccessKey,
            secret: s3Secret,
          };
      // The raw LiveKit Twirp endpoint uses protobuf JSON field names. Its
      // response uses snake_case (egress_id), unlike the JS SDK's camelCase
      // object properties. Send snake_case explicitly and accept both response
      // forms so a valid Egress job is not mistaken for a failed recording.
      const result = await egressRequest("StartRoomCompositeEgress", {
        room_name: roomName,
        audio_only: true,
        file_outputs: [{
          file_type: "MP3",
          filepath: path,
          s3: {
            ...s3Credentials,
            endpoint: s3Endpoint,
            region: s3Region,
            bucket: s3Bucket,
            force_path_style: true,
          },
        }],
      }, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
      const startedId = egressIdFrom(result);
      if (!startedId) {
        console.error("[livekit-room-recording] Egress start response had no ID", {
          keys: Object.keys(result),
          status: safeEgressCode(result.status),
          code: safeEgressCode(result.code),
          nestedKeys: ["egress_info", "egressInfo", "data", "result"]
            .filter((key) =>
              result[key] &&
              typeof result[key] === "object" &&
              !Array.isArray(result[key])
            )
            .map((key) => ({
              field: key,
              keys: Object.keys(result[key] as Record<string, unknown>),
            })),
        });
        throw new Error(
          `LiveKit returned no Egress ID (status: ${safeEgressCode(result.status)}, code: ${safeEgressCode(result.code)}). Check LiveKit Egress service health and logs.`,
        );
      }
      // A returned ID is not proof the recording is healthy: Egress can accept
      // the job and fail moments later (bad storage credentials, egress service
      // outage). Surface that instead of marking the room as recording.
      let lastError: string | null = null;
      let confirmedActive = false;
      for (let attempt = 0; attempt < 12; attempt++) {
        const job = await listEgress(startedId, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret)
          .catch((error) => {
            console.warn(
              "[livekit-room-recording] Egress status check failed",
              error instanceof Error ? error.name : "unknown error",
            );
            return null;
          });
        const state = recordingState(job?.status);
        if (state === "EGRESS_FAILED" || state === "EGRESS_ABORTED" || state === "EGRESS_LIMIT_REACHED") {
          lastError = state;
          break;
        }
        if (state === "EGRESS_ACTIVE") {
          confirmedActive = true;
          break;
        }
        if (state === "EGRESS_COMPLETE") {
          lastError = "EGRESS_COMPLETE";
          break;
        }
        await new Promise((resolve) => setTimeout(resolve, 1000));
      }
      if (lastError || !confirmedActive) {
        try {
          await egressRequest("StopEgress", { egress_id: startedId }, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
        } catch (stopError) {
          console.error(
            "[livekit-room-recording] failed to stop failed Egress",
            stopError instanceof Error ? stopError.name : "unknown error",
          );
        }
        throw new Error(
          lastError
            ? `LiveKit Egress did not remain active (${lastError}). Check Egress service health and storage configuration.`
            : "LiveKit returned an Egress ID, but its active state could not be confirmed. The recording was not marked active.",
        );
      }
      const { error: metadataError } = await admin.from("live_audio_rooms").update({
        "RecordingMetadata": {
          ...metadata,
          egress_id: startedId,
          egress_storage_path: path,
          egress_started_at: new Date().toISOString(),
          egress_active: true,
        },
      }).eq('PublicId', roomPublicId);
      if (metadataError) {
        // Do not leave an untracked Egress process recording indefinitely.
        try {
          await egressRequest("StopEgress", { egress_id: startedId }, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
        } catch (stopError) {
          console.error(
            "[livekit-room-recording] failed to stop untracked Egress",
            stopError instanceof Error ? stopError.name : "unknown error",
          );
        }
        throw new Error("Recording started, but room metadata could not be saved.");
      }
      return reply(200, { ok: true, egress_id: startedId });
    }

    if (!egressId || !storagePath) return reply(409, { error: "No server-side recording was found for this room." });
    // Check for an already-uploaded file first so retrying after a network
    // timeout does not try to stop an Egress job that has already completed.
    const folder = storagePath.split("/").slice(0, -1).join("/");
    const filename = storagePath.split("/").pop() ?? "";
    const fileExists = async () => {
      const { data, error } = await admin.storage.from(s3Bucket).list(folder, { search: filename, limit: 10 });
      return !error && Boolean(data?.some((item) => item.name === filename && Number(item.metadata?.size ?? 0) > 0));
    };
    let uploaded = await fileExists();
    if (!uploaded && metadata.egress_active === true) {
      try {
        await egressRequest("StopEgress", { egress_id: egressId }, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
      } catch (error) {
        // A repeated stop can return an error if the first request already
        // completed. Continue checking Storage before treating it as failure.
        console.warn(
          "[livekit-room-recording] StopEgress returned an error; checking upload",
          error instanceof Error ? error.name : "unknown error",
        );
      }
    }

    // Keep each Edge Function invocation below its execution deadline. The
    // client retries this idempotent stop request while Egress finishes
    // uploading; return the retained path so recovery never loses the file.
    for (let attempt = 0; !uploaded && attempt < 5; attempt++) {
      await new Promise((resolve) => setTimeout(resolve, 1000));
      uploaded = await fileExists();
    }
    if (!uploaded) {
      let egressStatus = "unknown";
      let egressError = "";
      try {
        const job = await listEgress(egressId, livekitHttpUrl(livekitUrl), livekitKey, livekitSecret);
        egressStatus = recordingState(job?.status);
        if (typeof job?.error === "string") egressError = job.error.slice(0, 300);
      } catch (statusError) {
        console.warn(
          "[livekit-room-recording] Egress status check failed after upload poll",
          statusError instanceof Error ? statusError.name : "unknown error",
        );
      }
      if (egressStatus === "EGRESS_FAILED" || egressStatus === "EGRESS_ABORTED" || egressStatus === "EGRESS_LIMIT_REACHED") {
        return reply(500, {
          error: `LiveKit Egress failed (${egressStatus})${egressError ? `: ${egressError}` : ""}. The recording metadata was retained for recovery.`,
        });
      }
      return reply(202, {
        ok: true,
        pending: true,
        storage_path: storagePath,
        egress_status: egressStatus,
        message: "Recording is still uploading. Retry the stop request to check finalization.",
      });
    }
    const stoppedAt = metadata.egress_active === true || typeof metadata.egress_stopped_at !== "string"
      ? new Date().toISOString()
      : metadata.egress_stopped_at;
    const { error: stoppedMetadataError } = await admin.from("live_audio_rooms").update({
      "RecordingMetadata": {
        ...metadata,
        egress_active: false,
        egress_stopped_at: stoppedAt,
        egress_storage_path: storagePath,
      },
    }).eq('PublicId', roomPublicId);
    if (stoppedMetadataError) {
      // The file is already in Storage. Return an error so the client can retry;
      // fileExists() makes the next stop request idempotent.
      throw new Error("Audio was uploaded, but recording metadata could not be finalized.");
    }
    const mimeType = storagePath.toLowerCase().endsWith(".mp3")
      ? "audio/mpeg"
      : storagePath.toLowerCase().endsWith(".ogg")
      ? "audio/ogg"
      : "application/octet-stream";
    const startedAtMs = typeof metadata.egress_started_at === "string"
      ? new Date(metadata.egress_started_at).getTime()
      : Number.NaN;
    const stoppedAtMs = new Date(stoppedAt).getTime();
    const durationSeconds = Number.isFinite(startedAtMs) && stoppedAtMs >= startedAtMs
      ? Math.round((stoppedAtMs - startedAtMs) / 1000)
      : 0;
    return reply(200, {
      ok: true,
      storage_path: storagePath,
      mime_type: mimeType,
      duration_seconds: durationSeconds,
    });
  } catch (error) {
    console.error(
      "[livekit-room-recording] request failed",
      error instanceof Error ? error.name : "unknown error",
    );
    return reply(500, { error: error instanceof Error ? error.message : "Server recording request failed." });
  }
});

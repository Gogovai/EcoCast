import { AgentDispatchClient, RoomServiceClient } from "npm:livekit-server-sdk@2.10.1";
import { createClient } from "npm:@supabase/supabase-js@2";
import { stopBackgroundAudioWorker } from "./stop_worker.ts";

// Postgres issues a random one-use job ticket. No user-provided paths are accepted.
// JWT verification is disabled for this internal pg_net callback; the ticket is
// checked server-side and the RPC is executable only by service_role.
Deno.serve(async (req) => {
  const finish = (status: number) => new Response(null, { status });
  if (req.method !== "POST") return finish(405);
  if (!(Number(req.headers.get("content-length")) > 0) ||
      Number(req.headers.get("content-length")) > 100) return finish(400);
  const body = await req.json().catch(() => null);
  if (typeof body?.ticket !== "string" || !/^[0-9a-f-]{36}$/.test(body.ticket)) return finish(400);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const livekitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
  const livekitKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
  const livekitSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
  if (![supabaseUrl, serviceKey, livekitUrl, livekitKey, livekitSecret].every(Boolean)) {
    console.error("[cleanup-room-music] Supabase or LiveKit server configuration is missing");
    return finish(503);
  }

  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
  const { data: roomId, error: roomError } = await admin.rpc("room_music_cleanup_room", {
    p_ticket: body.ticket,
  });
  if (roomError) {
    console.error("[cleanup-room-music] cleanup ticket lookup failed", roomError);
    return finish(503);
  }
  if (typeof roomId !== "string" || !roomId) return finish(404);

  const serverUrl = livekitUrl.replace(/^wss:/i, "https:").replace(/^ws:/i, "http:");
  const rooms = new RoomServiceClient(serverUrl, livekitKey, livekitSecret);
  const dispatches = new AgentDispatchClient(serverUrl, livekitKey, livekitSecret);
  try {
    // Stop the publisher before deleting its source object. Removing the
    // participant triggers the worker's disconnect cleanup and closes its
    // playback task/temp file; deleting pending dispatches prevents a
    // cold-start worker from joining after the room has ended.
    await stopBackgroundAudioWorker(roomId, rooms, dispatches);
  } catch (error) {
    console.error("[cleanup-room-music] background audio worker shutdown failed", error);
    return finish(503);
  }

  for (let i = 0; i < 25; i++) {
    const { data, error } = await admin.rpc("room_music_cleanup_batch", { p_ticket: body.ticket });
    if (error) {
      console.error("[cleanup-room-music] storage cleanup batch failed", error);
      return finish(503);
    }
    if (!Array.isArray(data)) return finish(404);
    if (!data.length) return finish(204);
    if (data.some((key) => typeof key !== "string" ||
        !/^[a-f0-9-]{36}\\/bg-music\\/[1-9][0-9]*\\/[a-f0-9-]{36}_[0-9]{1,9}_[0-9]{1,2}\\.(mp3|m4a|aac|ogg|wav)$/.test(key))) return finish(409);
    const removal = await admin.storage.from("audio").remove(data);
    if (removal.error) {
      console.error("[cleanup-room-music] storage object removal failed", removal.error);
      return finish(503);
    }
  }
  return finish(503);
});

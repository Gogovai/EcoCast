import { RoomServiceClient } from "npm:livekit-server-sdk@2.10.1";
import { TrackSource } from "npm:@livekit/protocol";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed." });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const livekitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
    const livekitKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
    const livekitSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
    if (![supabaseUrl, anonKey, serviceKey, livekitUrl, livekitKey, livekitSecret].every(Boolean)) {
      return reply(503, { error: "Live-room permission synchronization is not configured." });
    }

    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) return reply(401, { error: "Authentication required." });
    const authClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data: { user }, error: authError } = await authClient.auth.getUser();
    if (authError || !user) return reply(401, { error: "Invalid session." });

    let body: Record<string, unknown>;
    try {
      body = await req.json();
    } catch {
      return reply(400, { error: "Invalid JSON body." });
    }
    const roomPublicId = Number(body.room_id);
    const participantId = typeof body.participant_id === "string" ? body.participant_id.trim() : "";
    if (!Number.isSafeInteger(roomPublicId) || roomPublicId <= 0 || !participantId || participantId.length > 128) {
      return reply(400, { error: "Invalid room_id or participant_id." });
    }

    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
    const { data: room, error: roomError } = await admin.from("live_audio_rooms")
      .select('"Id","HostCreatorId","Status"')
      .eq('PublicId', roomPublicId)
      .maybeSingle();
    if (roomError || !room) return reply(404, { error: "Live room not found." });
    const isRoomHost = room["HostCreatorId"] === user.id;
    if (!isRoomHost && participantId !== user.id) {
      return reply(403, { error: "Only the room host can synchronize another participant's permissions." });
    }
    if (room["Status"] !== "live") return reply(409, { error: "Room is not live." });
    if (participantId === room["HostCreatorId"]) {
      return reply(400, { error: "The room host's permissions cannot be changed here." });
    }

    const roomName = String(room["Id"]);
    const livekitHttpUrl = livekitUrl.replace(/^wss:/i, "https:").replace(/^ws:/i, "http:");
    const rooms = new RoomServiceClient(livekitHttpUrl, livekitKey, livekitSecret);
    const participants = await rooms.listParticipants(roomName);
    const connected = participants.some((participant) => participant.identity === participantId);

    const { data: member, error: memberError } = await admin.from("live_room_members")
      .select('"Role","IsMuted","IsForceMuted"')
      .eq('RoomId', roomName)
      .eq('UserId', participantId)
      .is('LeftAt', null)
      .order('JoinedAt', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (memberError) {
      console.error("[livekit-sync-participant-role] member lookup failed", memberError);
      return reply(500, { error: "Could not verify the participant's current room role." });
    }

    // A user with no active membership must not retain a room connection.
    if (!member) {
      if (connected) {
        try {
          await rooms.removeParticipant(roomName, participantId);
        } catch (error) {
          console.error("[livekit-sync-participant-role] failed to remove inactive member", error);
          return reply(503, { error: "The inactive participant could not be removed from LiveKit." });
        }
      }

      // A host kick/ban removes the membership row rather than calling the
      // participant's own leave RPC. Keep presence and listener analytics in
      // sync so a removed listener is not counted as still in the room.
      const { error: presenceError } = await admin.from("live_room_presence")
        .delete()
        .eq("RoomId", roomName)
        .eq("UserId", participantId);
      if (presenceError) {
        console.error("[livekit-sync-participant-role] presence cleanup failed", presenceError);
        return reply(503, { error: "The participant was removed, but presence cleanup failed." });
      }
      const [presenceResult, memberResult] = await Promise.all([
        admin.from("live_room_presence")
          .select('"UserId"')
          .eq("RoomId", roomName)
          .eq("Status", "online"),
        admin.from("live_room_members")
          .select('"UserId"')
          .eq("RoomId", roomName)
          .eq("Role", "listener")
          .is("LeftAt", null),
      ]);
      if (presenceResult.error || memberResult.error) {
        console.error(
          "[livekit-sync-participant-role] listener count lookup failed",
          presenceResult.error ?? memberResult.error,
        );
        return reply(503, { error: "The participant was removed, but listener analytics could not be updated." });
      }
      const activeListenerIds = new Set((memberResult.data ?? []).map((row) => row["UserId"]));
      const listenerCount = (presenceResult.data ?? [])
        .filter((row) => activeListenerIds.has(row["UserId"])).length;
      const now = new Date().toISOString();
      const { error: roomCountError } = await admin.from("live_audio_rooms")
        .update({ ListenerCount: listenerCount, UpdatedAt: now })
        .eq("Id", roomName);
      const { error: analyticsError } = await admin.from("live_room_analytics")
        .upsert({ RoomId: roomName, CurrentListeners: listenerCount, UpdatedAt: now }, { onConflict: "RoomId" });
      if (roomCountError || analyticsError) {
        console.error("[livekit-sync-participant-role] listener count persistence failed", roomCountError ?? analyticsError);
        return reply(503, { error: "The participant was removed, but listener counts could not be saved." });
      }
      return reply(200, { ok: true, connected: false, removed: connected, can_publish: false });
    }

    const role = String(member["Role"] ?? "listener");
    const muted = member["IsMuted"] === true || member["IsForceMuted"] === true;
    const canPublish = (role === "co_host" || role === "speaker") && !muted;
    if (!connected) {
      // A future token is minted from the canonical DB role by livekit-token.
      return reply(200, { ok: true, connected: false, can_publish: canPublish });
    }

    try {
      // LiveKit Cloud revokes the participant's old token and unpublishes tracks
      // when publish permission is revoked. This is server-enforced; the UI's
      // stage stream and reconnect logic are only a second layer.
      await rooms.updateParticipant(roomName, participantId, undefined, {
        canSubscribe: true,
        canPublish,
        canPublishData: canPublish,
        canPublishSources: canPublish ? [TrackSource.MICROPHONE] : [],
      });
    } catch (error) {
      console.error("[livekit-sync-participant-role] permission update failed", error);
      // Fail closed for the active connection. A retry can synchronize the
      // canonical role once LiveKit's permission API is reachable again.
      try {
        await rooms.removeParticipant(roomName, participantId);
      } catch (removeError) {
        console.error("[livekit-sync-participant-role] fail-closed disconnect failed", removeError);
      }
      return reply(503, { error: "LiveKit permissions could not be synchronized; the participant was disconnected when possible." });
    }

    return reply(200, { ok: true, connected: true, can_publish: canPublish });
  } catch (error) {
    console.error("[livekit-sync-participant-role]", error);
    return reply(500, { error: "Could not synchronize LiveKit participant permissions." });
  }
});

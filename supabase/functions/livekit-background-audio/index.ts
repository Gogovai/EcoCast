import { AgentDispatchClient, RoomServiceClient } from "npm:livekit-server-sdk@2.10.1";
import { DataPacket_Kind } from "npm:@livekit/protocol";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};
function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), { status, headers });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  try {
    const url = Deno.env.get("SUPABASE_URL") ?? "";
    const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const lkUrl = Deno.env.get("LIVEKIT_URL") ?? "";
    const lkKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
    const lkSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
    if (!url || !anon || !service || !lkUrl || !lkKey || !lkSecret) {
      return reply(503, { error: "Server audio integration is not configured." });
    }
    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) return reply(401, { error: "Authentication required." });
    const authClient = createClient(url, anon, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data: { user }, error: authError } = await authClient.auth.getUser();
    if (authError || !user) return reply(401, { error: "Invalid session." });

    const body = await req.json();
    const roomId = Number(body.room_id);
    const trackUrl = typeof body.url === "string" ? body.url.trim() : "";
    const volume = Number(body.volume);
    const playing = body.is_playing === true;
    if (!Number.isSafeInteger(roomId) || roomId <= 0) return reply(400, { error: "Invalid room_id." });
    if (!Number.isFinite(volume) || volume < 0 || volume > 1) return reply(400, { error: "Invalid volume." });

    // Only publish objects from EcoCast's own public audio bucket. A host must
    // not be able to turn the agent into a proxy for arbitrary external URLs or
    // another Supabase project's objects.
    if (playing) {
      let requestedUrl: URL;
      let projectUrl: URL;
      try {
        requestedUrl = new URL(trackUrl);
        projectUrl = new URL(url);
      } catch {
        return reply(400, { error: "Invalid audio URL." });
      }
      const allowedExtensions = new Set([".mp3", ".wav", ".m4a", ".aac", ".ogg"]);
      const pathname = requestedUrl.pathname.toLowerCase();
      const extension = pathname.slice(pathname.lastIndexOf("."));
      if (
        requestedUrl.protocol !== "https:" ||
        requestedUrl.hostname !== projectUrl.hostname ||
        requestedUrl.port !== "" ||
        requestedUrl.username !== "" ||
        requestedUrl.password !== "" ||
        !pathname.startsWith("/storage/v1/object/public/audio/") ||
        pathname.split("/").some((part) => part === "." || part === "..") ||
        !allowedExtensions.has(extension)
      ) {
        return reply(400, { error: "Choose an audio file from EcoCast's public audio library." });
      }
    }

    const admin = createClient(url, service, { auth: { persistSession: false } });
    const { data: room, error } = await admin.from("live_audio_rooms")
      .select('"Id","HostCreatorId","Status"').eq('PublicId', roomId).maybeSingle();
    if (error || !room) return reply(404, { error: "Live room not found." });
    if (room["HostCreatorId"] !== user.id) return reply(403, { error: "Only the host can control room audio." });
    if (room["Status"] !== "live") return reply(409, { error: "Room is not live." });

    const roomName = String(room["Id"]);
    const serverUrl = lkUrl.replace(/^wss:/i, "https:").replace(/^ws:/i, "http:");
    const rooms = new RoomServiceClient(serverUrl, lkKey, lkSecret);
    const dispatches = new AgentDispatchClient(serverUrl, lkKey, lkSecret);
    const command = {
      type: "ecocast.background_audio",
      action: playing ? "play" : "pause",
      url: trackUrl || null,
      volume,
      requested_by: user.id,
      room_name: roomName,
      issued_at: Math.floor(Date.now() / 1000),
      command_id: crypto.randomUUID(),
    };
    // Room data packets can be published by any participant with data rights.
    // Sign the exact payload with the LiveKit API secret so only this trusted
    // Edge Function can control the background-audio agent.
    const payload = JSON.stringify(command);
    const signingKey = await crypto.subtle.importKey(
      "raw",
      new TextEncoder().encode(lkSecret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const signatureBytes = new Uint8Array(
      await crypto.subtle.sign("HMAC", signingKey, new TextEncoder().encode(payload)),
    );
    const signature = Array.from(signatureBytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
    const packet = new TextEncoder().encode(JSON.stringify({
      type: "ecocast.background_audio_command", payload, signature,
    }));
    const participants = await rooms.listParticipants(roomName);
    const publisher = participants.find((participant) => {
      try { return JSON.parse(participant.metadata || "{}").ecocast_role === "background_audio_publisher"; }
      catch { return false; }
    });
    if (publisher) {
      // Do not broadcast the signed command to listeners: a listener could
      // capture and replay a valid host command. Deliver it only to the
      // background-audio publisher participant.
      await rooms.sendData(roomName, packet, DataPacket_Kind.RELIABLE, {
        destinationIdentities: [publisher.identity],
      });
    } else {
      // Refresh a pending dispatch with the newest URL/volume, and cancel it
      // when the host pauses before the agent has finished joining.
      const existing = await dispatches.listDispatch(roomName);
      for (const item of existing) {
        if (item.agentName === "ecocast-background-audio") {
          await dispatches.deleteDispatch(item.id, roomName);
        }
      }
      if (playing) {
        await dispatches.createDispatch(roomName, "ecocast-background-audio", {
          metadata: JSON.stringify({ room_id: roomName, url: trackUrl, volume, owner_id: user.id }),
        });

        // A successful dispatch request alone does not mean the agent joined
        // the room or can publish music. Wait briefly for its participant
        // identity; otherwise fail the request so the app rolls back its
        // optimistic "playing" state and shows a useful configuration error.
        let readyPublisher: (typeof participants)[number] | undefined;
        for (let attempt = 0; attempt < 12; attempt++) {
          await new Promise((resolve) => setTimeout(resolve, 500));
          const connected = await rooms.listParticipants(roomName);
          readyPublisher = connected.find((participant) => {
            try {
              return JSON.parse(participant.metadata || "{}").ecocast_role === "background_audio_publisher";
            } catch {
              return false;
            }
          });
          if (readyPublisher) break;
        }

        if (!readyPublisher) {
          return reply(503, {
            error: "The background-audio agent did not join the room. Verify that the LiveKit background-audio agent is deployed and ready.",
          });
        }

        // Deliver the signed command after the publisher is connected so the
        // exact requested track and volume are applied even if its initial
        // dispatch metadata was delayed or stale.
        await rooms.sendData(roomName, packet, DataPacket_Kind.RELIABLE, {
          destinationIdentities: [readyPublisher.identity],
        });
      }
    }
    return reply(200, { ok: true, action: playing ? "play" : "pause" });
  } catch (error) {
    console.error("[livekit-background-audio]", error);
    return reply(500, { error: "Could not control LiveKit background audio." });
  }
});

import { AgentDispatchClient, RoomServiceClient } from "npm:livekit-server-sdk@2.10.1";
import { DataPacket_Kind, TrackType } from "npm:@livekit/protocol";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { pendingAudioCommandId } from "./dispatch_retry_policy.mjs";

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
    const controlSecret = Deno.env.get("ECOCAST_AUDIO_CONTROL_SECRET") || lkSecret;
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
    // Read-only confirmation endpoint for a host whose previous play request
    // hit the 25s cold-start limit. Polling does not dispatch a second job,
    // replace the selected track or change the worker's music state.
    if (body.action === "status") {
      const commandId = typeof body.command_id === "string" ? body.command_id : "";
      if (!commandId || commandId.length > 128) {
        return reply(400, { error: "Invalid background audio command ID." });
      }
      const expectedState = playing ? "playing" : "paused";
      const current = await rooms.listParticipants(roomName);
      const matching = current.find((participant) => {
        try {
          const meta = JSON.parse(participant.metadata || "{}");
          return meta.ecocast_role === "background_audio_publisher" &&
            meta.ecocast_command_id === commandId;
        } catch {
          return false;
        }
      });
      if (!matching) return reply(200, { ok: true, ready: false, state: "starting" });
      const meta = JSON.parse(matching.metadata || "{}");
      if (meta.ecocast_audio_state === "error") {
        return reply(200, {
          ok: false,
          ready: false,
          code: "audio_worker_failed",
          error: "The music worker could not decode or play this file. Choose another supported track or check the worker logs.",
        });
      }
      const ready = meta.ecocast_audio_state === expectedState &&
        (expectedState !== "playing" ||
          (matching.tracks ?? []).some((track) => track.type === TrackType.AUDIO));
      return reply(200, {
        ok: true,
        ready,
        state: ready ? expectedState : "starting",
      });
    }
    const dispatches = new AgentDispatchClient(serverUrl, lkKey, lkSecret);
    const command = {
      type: "ecocast.background_audio",
      action: body.action === "volume" && playing ? "volume" : playing ? "play" : "pause",
      url: trackUrl || null,
      volume,
      requested_by: user.id,
      room_name: roomName,
      issued_at: Math.floor(Date.now() / 1000),
      command_id: String(crypto.randomUUID()),
    };
    // Room data packets can be published by any participant with data rights.
    // Use a shared control key because LiveKit Cloud can provision worker
    // credentials that differ from the Edge Function's LiveKit API key pair.
    const payload = JSON.stringify(command);
    const signingKey = await crypto.subtle.importKey(
      "raw",
      new TextEncoder().encode(controlSecret),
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
    const failedPublisher = participants.some((participant) => {
      try {
        const meta = JSON.parse(participant.metadata || "{}");
        return meta.ecocast_role === "background_audio_publisher" &&
          meta.ecocast_audio_state === "error";
      } catch {
        return false;
      }
    });
    const publisher = participants.find((participant) => {
      try {
        const meta = JSON.parse(participant.metadata || "{}");
        // A worker that reported a decoder/playback failure cannot recover
        // through room data alone when its entrypoint is shutting down.
        // Re-dispatch it instead of addressing a failed participant.
        return meta.ecocast_role === "background_audio_publisher" &&
          meta.ecocast_audio_state !== "error";
      } catch {
        return false;
      }
    });
    if (publisher) {
      // Deliver the signed command only to the trusted audio publisher.
      await rooms.sendData(roomName, packet, DataPacket_Kind.RELIABLE, {
        destinationIdentities: [publisher.identity],
      });
    } else {
      const existing = (await dispatches.listDispatch(roomName)).filter(
        (item) => item.agentName === "ecocast-background-audio",
      );

      // A cold-start worker can take longer than the request's confirmation
      // window to download and decode the track. Previously every Retry
      // deleted its still-starting job and reset the cold start to zero.
      // Keep a pending dispatch when the exact track/host/volume match.
      const pendingCommandId = playing && !failedPublisher
        ? pendingAudioCommandId(existing, {
          roomName,
          ownerId: user.id,
          trackUrl,
          volume,
        })
        : null;
      if (pendingCommandId !== null) {
        // Reuse only a *recent* matching cold start. Its worker reports the
        // original command ID. An abandoned job expires and is restarted.
        command.command_id = pendingCommandId;
      } else {
        // Changing the track, volume or host replaces the old job on purpose.
        for (const item of existing) {
          await dispatches.deleteDispatch(item.id, roomName);
        }
        if (playing) {
          await dispatches.createDispatch(roomName, "ecocast-background-audio", {
            metadata: JSON.stringify({
              room_id: roomName,
              url: trackUrl,
              volume,
              owner_id: user.id,
              command_id: command.command_id,
              started_at_ms: Date.now(),
            }),
          });
        }
      }
    }

    // Confirm the worker applied this exact command. Track publication alone
    // can succeed even if the decoder/playback task has already failed.
    if (publisher || playing) {
      const expectedState = playing ? "playing" : "paused";
      const hasAcknowledgedAudioState = (current: typeof participants) =>
        current.some((participant) => {
          try {
            const metadata = JSON.parse(participant.metadata || "{}");
            if (
              metadata.ecocast_role !== "background_audio_publisher" ||
              metadata.ecocast_audio_state !== expectedState ||
              metadata.ecocast_command_id !== command.command_id
            ) {
              return false;
            }
            return expectedState !== "playing" ||
              (participant.tracks ?? []).some((track) => track.type === TrackType.AUDIO);
          } catch {
            return false;
          }
        });

      const hasReportedDecoderFailure = (current: typeof participants) =>
        current.some((participant) => {
          try {
            const meta = JSON.parse(participant.metadata || "{}");
            return meta.ecocast_role === "background_audio_publisher" &&
              meta.ecocast_audio_state === "error" &&
              meta.ecocast_command_id === command.command_id;
          } catch {
            return false;
          }
        });
      let current = await rooms.listParticipants(roomName);
      let ready = hasAcknowledgedAudioState(current);
      // Permit bounded worker cold-start time, but fail immediately if the
      // worker explicitly says decoding/playing failed. A failed track is
      // not a startup delay and must not be retried for another 40 seconds.
      for (let attempt = 0; attempt < 50 && !ready; attempt++) {
        if (hasReportedDecoderFailure(current)) {
          return reply(422, {
            code: "audio_worker_failed",
            error: "The selected audio file could not be played. Try another MP3 or WAV file, or check the LiveKit agent logs.",
          });
        }
        await new Promise((resolve) => setTimeout(resolve, 500));
        current = await rooms.listParticipants(roomName);
        ready = hasAcknowledgedAudioState(current);
      }
      if (!ready && hasReportedDecoderFailure(current)) {
        return reply(422, {
          code: "audio_worker_failed",
          error: "The selected audio file could not be played. Try another MP3 or WAV file, or check the LiveKit agent logs.",
        });
      }
      if (!ready) {
        // A 503 explicitly means confirmation timed out, not necessarily
        // that playback failed. The caller may safely poll this exact
        // command_id without dispatching or downloading the track again.
        console.warn("[livekit-background-audio] confirmation_timeout", {
          room_id: roomId,
          action: command.action,
          publisher_connected: Boolean(publisher),
          command_id: command.command_id,
        });
        return reply(503, {
          code: "audio_agent_not_ready",
          command_id: command.command_id,
          retryable: true,
          retry_after_seconds: 2,
          error: playing
            ? "Music is still starting or the LiveKit worker is unavailable. The app will check for confirmation automatically."
            : "Music pause was not confirmed. The app will check again automatically.",
        });
      }
    }

    return reply(200, { ok: true, action: playing ? "play" : "pause" });
  } catch (error) {
    console.error("[livekit-background-audio]", error);
    return reply(500, { error: "Could not control LiveKit background audio." });
  }
});

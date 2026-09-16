// Supabase Edge Function: finalize-live-recording
//
// Called by the Flutter app when a live room ends with a recording.
// Receives audio bytes, uploads to Supabase Storage, creates an episode.
//
// POST { room_id: string, audio: base64, duration: number, mime_type: string }
// Returns { ok: boolean, episode_public_id?: number, error?: string }

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  // Handle CORS preflight.
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // Authenticate the user.
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(
        JSON.stringify({ ok: false, error: "Missing authorization" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: authHeader } } }
    );

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser();

    if (authError || !user) {
      return new Response(
        JSON.stringify({ ok: false, error: "Unauthorized" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Parse request body.
    const { room_id, audio, duration, mime_type, markers } = await req.json();

    if (!room_id || !audio) {
      return new Response(
        JSON.stringify({ ok: false, error: "Missing room_id or audio" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Verify the user is the host of this room.
    const serviceClient = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const { data: room, error: roomError } = await serviceClient
      .from("live_audio_rooms")
      .select('"Id", "HostCreatorId", "Title", "Description", "CoverImageUrl", "Category", "StartedAt", "EndedAt", "RecordingMetadata"')
      .eq('"PublicId"', room_id)
      .single();

    if (roomError || !room) {
      return new Response(
        JSON.stringify({ ok: false, error: "Room not found" }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (room["HostCreatorId"] !== user.id) {
      return new Response(
        JSON.stringify({ ok: false, error: "Not the room host" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // ── Idempotency guard ──────────────────────────────────────────────
    // A retried end-live (network blip, double tap) must never create a
    // duplicate episode. If this room already produced one, return it.
    const existingMeta = (room["RecordingMetadata"] ?? {}) as Record<string, unknown>;
    const existingEpisodeId = existingMeta["episode_public_id"];
    if (existingEpisodeId != null) {
      const { data: existingEpisode } = await serviceClient
        .from("episodes")
        .select('"PublicId", "AudioUrl"')
        .eq('"PublicId"', Number(existingEpisodeId))
        .maybeSingle();
      if (existingEpisode) {
        return new Response(
          JSON.stringify({
            ok: true,
            idempotent: true,
            episode_public_id: existingEpisode["PublicId"],
            audio_url: existingEpisode["AudioUrl"],
          }),
          { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      // The referenced episode was deleted — fall through and recreate.
    }

    // Decode base64 audio to bytes.
    const audioBytes = Uint8Array.from(atob(audio), (c) => c.charCodeAt(0));

    // Upload to Supabase Storage.
    const ext = mime_type?.includes("webm")
      ? "webm"
      : mime_type?.includes("ogg")
        ? "ogg"
        : mime_type?.includes("mp4")
          ? "m4a"
          : "webm";

    const storagePath = `${user.id}/${room_id}_${Date.now()}.${ext}`;

    const { error: uploadError } = await serviceClient.storage
      .from("audio")
      .upload(storagePath, audioBytes, {
        contentType: mime_type || "audio/webm",
        upsert: false,
      });

    if (uploadError) {
      console.error("[finalize-live] Upload failed:", uploadError);
      return new Response(
        JSON.stringify({ ok: false, error: "Upload failed: " + uploadError.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Get public URL.
    const { data: urlData } = serviceClient.storage
      .from("audio")
      .getPublicUrl(storagePath);

    const audioUrl = urlData?.publicUrl;
    if (!audioUrl) {
      return new Response(
        JSON.stringify({ ok: false, error: "Failed to get public URL" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Find the creator's podcast (use most recent, or create one).
    let podcastId: string | null = null;

    const { data: existingPodcast } = await serviceClient
      .from("podcasts")
      .select('"Id"')
      .eq('"CreatorId"', user.id)
      .order('"CreatedAt"', { ascending: false })
      .limit(1)
      .maybeSingle();

    if (existingPodcast) {
      podcastId = existingPodcast["Id"];
    } else {
      // Auto-create a podcast for this creator.
      const { data: newPodcast, error: podcastError } = await serviceClient
        .from("podcasts")
        .insert({
          '"CreatorId"': user.id,
          '"Title"': room["Title"] || "Live Recordings",
          '"Description"': "Recordings from live sessions",
          '"CoverImageUrl"': room["CoverImageUrl"],
          '"Status"': "published",
          '"IsPublic"': true,
        })
        .select('"Id"')
        .single();

      if (podcastError || !newPodcast) {
        console.error("[finalize-live] Podcast creation failed:", podcastError);
        return new Response(
          JSON.stringify({ ok: false, error: "Failed to create podcast" }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      podcastId = newPodcast["Id"];
    }

    // Create episode from the live recording.
    const startedAt = room["StartedAt"] ? new Date(room["StartedAt"]) : new Date();
    const endedAt = room["EndedAt"] ? new Date(room["EndedAt"]) : new Date();
    const roomDurationSeconds = Math.max(
      0,
      Math.round((endedAt.getTime() - startedAt.getTime()) / 1000)
    );
    const durationSeconds = Number(duration) > 0 ? Number(duration) : roomDurationSeconds;

    // episodes."Duration" is a Postgres interval — PostgREST accepts ISO
    // 8601 interval strings (the Flutter repository writes the same shape).
    const h = Math.floor(durationSeconds / 3600);
    const m = Math.floor((durationSeconds % 3600) / 60);
    const s = durationSeconds % 60;
    const durationIso = `PT${h}H${m}M${s}S`;

    const nowIso = new Date().toISOString();

    const { data: episode, error: episodeError } = await serviceClient
      .from("episodes")
      .insert({
        '"PodcastId"': podcastId,
        '"Title"': room["Title"] || "Live Recording",
        '"Description"': room["Description"] || "Recorded from a live session",
        '"AudioUrl"': audioUrl,
        '"Duration"': durationIso,
        '"ThumbnailUrl"': room["CoverImageUrl"],
        '"IsPublished"': true,
        '"Status"': "published",
        '"PublishedAt"': nowIso,
        '"Guid"': audioUrl,
      })
      .select('"PublicId"')
      .single();

    if (episodeError || !episode) {
      console.error("[finalize-live] Episode creation failed:", episodeError);
      return new Response(
        JSON.stringify({ ok: false, error: "Failed to create episode: " + (episodeError?.message || "unknown") }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Update room recording metadata — as a jsonb object (not a string) and
    // write the room's END STATE so the state machine is observable.
    await serviceClient
      .from("live_audio_rooms")
      .update({
        '"RecordingMetadata"': {
          storage_path: storagePath,
          audio_url: audioUrl,
          episode_public_id: episode["PublicId"],
          duration: durationSeconds,
          finalized_at: nowIso,
          // Moments the host flagged while recording (edit markers).
          markers: Array.isArray(markers) ? markers : [],
        },
      })
      .eq('"PublicId"', room_id);

    console.log(
      `[finalize-live] Episode created: ${episode["PublicId"]}, audio: ${audioUrl}`
    );

    return new Response(
      JSON.stringify({
        ok: true,
        episode_public_id: episode["PublicId"],
        audio_url: audioUrl,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    console.error("[finalize-live] Unhandled error:", err);
    return new Response(
      JSON.stringify({ ok: false, error: "Internal error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});

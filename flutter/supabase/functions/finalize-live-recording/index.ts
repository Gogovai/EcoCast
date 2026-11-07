// Supabase Edge Function: finalize-live-recording
//
// Called by the Flutter app when a live room ends with a recording.
// Receives audio bytes, uploads to Supabase Storage, creates an episode.
//
// POST { room_id: string, storage_path: string, duration: number, mime_type: string }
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
    const { room_id, storage_path, duration, mime_type, markers } = await req.json();

    if (!room_id || !storage_path) {
      return new Response(
        JSON.stringify({ ok: false, error: "Missing room_id or storage_path" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (typeof storage_path !== "string" || !storage_path.trim()) {
      return new Response(
        JSON.stringify({ ok: false, error: "Invalid storage_path" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }
    const normalizedStoragePath = storage_path.trim();
    if (
      normalizedStoragePath.startsWith("/") ||
      normalizedStoragePath.split("/").some((segment: string) => segment === "." || segment === "..")
    ) {
      return new Response(
        JSON.stringify({ ok: false, error: "Invalid storage_path" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // A host may finalize only files inside their own audio-storage namespace.
    // This prevents a valid host token from republishing another user's file.
    if (
      typeof room_id !== "number" && typeof room_id !== "string" ||
      !Number.isSafeInteger(Number(room_id)) || Number(room_id) <= 0 ||
      typeof storage_path !== "string" ||
      storage_path.length > 512 ||
      storage_path.startsWith("/") ||
      storage_path.split("/").length !== 2 ||
      storage_path.split("/").some((part: string) => !part || part === "." || part === "..")
    ) {
      return new Response(
        JSON.stringify({ ok: false, error: "Invalid room_id or storage_path" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const allowedMimeTypes = new Set([
      "audio/ogg", "audio/webm", "audio/mp4", "audio/aac",
      "audio/mpeg", "audio/wav", "audio/x-wav",
    ]);
    const normalizedMimeType = typeof mime_type === "string"
      ? mime_type.split(";")[0].trim().toLowerCase()
      : "";
    if (normalizedMimeType && !allowedMimeTypes.has(normalizedMimeType)) {
      return new Response(
        JSON.stringify({ ok: false, error: "Unsupported recording MIME type" }),
        { status: 415, headers: { ...corsHeaders, "Content-Type": "application/json" } }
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
      .eq('PublicId', room_id)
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

    // A creator may only publish their own uploaded audio or this room's
    // server-side Egress object. Never let a caller turn another user's
    // private recording path into a public episode.
    const roomMetadata = (room["RecordingMetadata"] ?? {}) as Record<string, unknown>;
    const serverRecordingPath = roomMetadata["egress_storage_path"];
    const isOwnUpload = normalizedStoragePath.startsWith(`${user.id}/`);
    const isThisRoomEgress = typeof serverRecordingPath === "string" && serverRecordingPath === normalizedStoragePath;
    if (!isOwnUpload && !isThisRoomEgress) {
      return new Response(
        JSON.stringify({ ok: false, error: "Recording path does not belong to this creator or room" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (!storage_path.startsWith(`${user.id}/`)) {
      return new Response(
        JSON.stringify({ ok: false, error: "Recording path does not belong to this host" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // ── Idempotency guard ──────────────────────────────────────────────
    // A retried end-live (network blip, double tap) must never create a
    // duplicate episode. If this room already produced one, return it.
    const existingMeta = (room["RecordingMetadata"] ?? {}) as Record<string, unknown>;
    const existingEpisodeId = existingMeta["episode_public_id"];
    if (existingEpisodeId != null && existingMeta["storage_path"] === storage_path) {
      const { data: existingEpisode } = await serviceClient
        .from("episodes")
        .select('"PublicId", "AudioUrl"')
        .eq('PublicId', Number(existingEpisodeId))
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

    // Recovery guard: metadata can fail to persist after the episode insert.
    // The storage URL is deterministic, so find an already-created episode
    // before attempting another insert for the same recording.
    const { data: episodeByAudioUrl } = await serviceClient
      .from("episodes")
      .select('"PublicId", "AudioUrl"')
      .eq('Guid', serviceClient.storage.from("audio").getPublicUrl(storage_path).data.publicUrl)
      .maybeSingle();
    if (episodeByAudioUrl) {
      await serviceClient
        .from("live_audio_rooms")
        .update({
          RecordingMetadata: {
            ...existingMeta,
            storage_path,
            audio_url: episodeByAudioUrl["AudioUrl"],
            episode_public_id: episodeByAudioUrl["PublicId"],
            finalized_at: new Date().toISOString(),
          },
        })
        .eq('PublicId', room_id);
      return new Response(
        JSON.stringify({
          ok: true,
          idempotent: true,
          episode_public_id: episodeByAudioUrl["PublicId"],
          audio_url: episodeByAudioUrl["AudioUrl"],
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Verify the object exists in the expected bucket before publishing a URL.
    const { data: storedObject, error: storageError } = await serviceClient.storage
      .from("audio")
      .list(user.id, { search: storage_path.slice(user.id.length + 1), limit: 100 });
    const requestedName = storage_path.slice(user.id.length + 1);
    if (storageError || !storedObject?.some((item) => item.name === requestedName && Number(item.metadata?.size ?? 0) > 0)) {
      return new Response(
        JSON.stringify({ ok: false, error: "Recording file was not found in the audio bucket" }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Verify the object exists before publishing a URL that could otherwise
    // point to a missing file and create a broken episode.
    const folder = normalizedStoragePath.split("/").slice(0, -1).join("/");
    const filename = normalizedStoragePath.split("/").pop() ?? "";
    if (!filename) {
      return new Response(
        JSON.stringify({ ok: false, error: "Invalid recording filename" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }
    const { data: storedFiles, error: storageListError } = await serviceClient.storage
      .from("audio")
      .list(folder, { search: filename, limit: 10 });
    const storedFile = storedFiles?.find((item) => item.name === filename);
    if (storageListError || !storedFile || Number(storedFile.metadata?.size ?? 0) <= 0) {
      return new Response(
        JSON.stringify({ ok: false, error: "Recording file is not present in audio storage" }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Get public URL for the verified uploaded file.
    const { data: urlData } = serviceClient.storage
      .from("audio")
      .getPublicUrl(normalizedStoragePath);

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
      .eq('CreatorId', user.id)
      .order('CreatedAt', { ascending: false })
      .limit(1)
      .maybeSingle();

    if (existingPodcast) {
      podcastId = existingPodcast["Id"];
    } else {
      // Auto-create a podcast for this creator.
      const { data: newPodcast, error: podcastError } = await serviceClient
        .from("podcasts")
        .insert({
          CreatorId: user.id,
          Title: room["Title"] || "Live Recordings",
          Description: "Recordings from live sessions",
          Category: room["Category"] || "Other",
          Language: "en",
          CoverImageUrl: room["CoverImageUrl"],
          IsPublic: true,
          IsVerified: false,
          FollowersCount: 0,
          EpisodeCount: 0,
          TotalPlays: 0,
          CreatedAt: new Date().toISOString(),
          Status: "published",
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
    const now = Date.now();
    const startedAtMs = room["StartedAt"] ? new Date(room["StartedAt"]).getTime() : now;
    const endedAtMs = room["EndedAt"] ? new Date(room["EndedAt"]).getTime() : now;
    const roomDurationSeconds =
      Number.isFinite(startedAtMs) && Number.isFinite(endedAtMs)
        ? Math.max(0, Math.round((endedAtMs - startedAtMs) / 1000))
        : 0;

    // Prefer a validated client duration for local recordings. For Egress,
    // derive the duration from its own start/stop timestamps rather than the
    // whole live-room lifetime (recording may have started later).
    const requestedDuration = Number(duration);
    const validRequestedDuration =
      Number.isFinite(requestedDuration) &&
      requestedDuration > 0 &&
      requestedDuration <= 7 * 24 * 60 * 60;
    const egressStartedAtMs = typeof existingMeta["egress_started_at"] === "string"
      ? new Date(existingMeta["egress_started_at"] as string).getTime()
      : Number.NaN;
    const egressStoppedAtMs = typeof existingMeta["egress_stopped_at"] === "string"
      ? new Date(existingMeta["egress_stopped_at"] as string).getTime()
      : Number.NaN;
    const egressDurationSeconds =
      Number.isFinite(egressStartedAtMs) &&
      Number.isFinite(egressStoppedAtMs) &&
      egressStoppedAtMs >= egressStartedAtMs
        ? Math.round((egressStoppedAtMs - egressStartedAtMs) / 1000)
        : null;
    const durationSeconds = validRequestedDuration
      ? Math.round(requestedDuration)
      : egressDurationSeconds ?? roomDurationSeconds;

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
        CreatorId: user.id,
        PodcastId: podcastId,
        Title: room["Title"] || "Live Recording",
        Description: room["Description"] || "Recorded from a live session",
        AudioUrl: audioUrl,
        Duration: durationIso,
        ThumbnailUrl: room["CoverImageUrl"],
        // Save mixed live audio for host review, not public discovery.
        // The editor publishes only after the creator explicitly chooses Publish.
        IsPublished: false,
        Status: "draft",
        PlayCount: 0,
        CreatedAt: nowIso,
        PublishedAt: null,
        Guid: audioUrl,
      })
      .select('"PublicId"')
      .single();

    if (episodeError?.code === "23505") {
      // A parallel retry may have inserted the same stable recording GUID
      // after the earlier lookup. Recover that winner instead of reporting a
      // duplicate-finalization failure to the creator.
      const { data: concurrentEpisode, error: concurrentLookupError } = await serviceClient
        .from("episodes")
        .select('"PublicId", "AudioUrl"')
        .eq('Guid', audioUrl)
        .maybeSingle();
      if (!concurrentLookupError && concurrentEpisode) {
        const { error: recoveryMetadataError } = await serviceClient
          .from("live_audio_rooms")
          .update({
            RecordingMetadata: {
              ...existingMeta,
              storage_path: normalizedStoragePath,
              audio_url: concurrentEpisode["AudioUrl"],
              episode_public_id: concurrentEpisode["PublicId"],
              duration: durationSeconds,
              finalized_at: nowIso,
              markers: Array.isArray(markers) ? markers : [],
            },
          })
          .eq('PublicId', room_id);
        if (recoveryMetadataError) {
          console.error("[finalize-live] Duplicate recovery metadata update failed:", recoveryMetadataError);
          return new Response(
            JSON.stringify({ ok: false, error: "Recording already exists, but room metadata recovery failed. Retry finalization." }),
            { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
        return new Response(
          JSON.stringify({
            ok: true,
            idempotent: true,
            episode_public_id: concurrentEpisode["PublicId"],
            audio_url: concurrentEpisode["AudioUrl"],
          }),
          { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    if (episodeError || !episode) {
      console.error("[finalize-live] Episode creation failed:", episodeError);
      return new Response(
        JSON.stringify({ ok: false, error: "Failed to create episode: " + (episodeError?.message || "unknown") }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Update room recording metadata — as a jsonb object (not a string) and
    // write the room's END STATE so the state machine is observable.
    const { error: recordingMetadataError } = await serviceClient
      .from("live_audio_rooms")
      .update({
        RecordingMetadata: {
          ...existingMeta,
          storage_path: normalizedStoragePath,
          audio_url: audioUrl,
          episode_public_id: episode["PublicId"],
          duration: durationSeconds,
          finalized_at: nowIso,
          // Moments the host flagged while recording (edit markers).
          markers: Array.isArray(markers) ? markers : [],
        },
      })
      .eq('PublicId', room_id);

    if (recordingMetadataError) {
      console.error("[finalize-live] Episode created but recording metadata update failed:", recordingMetadataError);
      return new Response(
        JSON.stringify({
          ok: false,
          error: "Episode was created, but room recording metadata could not be updated. Retry finalization.",
          episode_public_id: episode["PublicId"],
        }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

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

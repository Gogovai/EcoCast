-- ============================================================================
-- EcoCast · Connect Episodes
-- ----------------------------------------------------------------------------
-- Adds episode metadata (waveform, transcript, chapter markers), an
-- episode-statistics RPC (plays / likes / comments / downloads / bookmarks),
-- and supporting grants. Repository-layer only — no UI changes.
--
-- The `likes` / `bookmarks` tables already support `content_type = 'episode'`
-- and `episode_downloads` / `listening_history` already track downloads and
-- playback (playback resume + recently played via `record_play`). Episode
-- uploads reuse the existing private `audio` + public `thumbnails` buckets.
-- ============================================================================

-- ── 1. Episode metadata columns ─────────────────────────────────────────
ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "WaveformData" jsonb,
  ADD COLUMN IF NOT EXISTS "Transcript" text,
  ADD COLUMN IF NOT EXISTS "Chapters" jsonb;

-- ── 2. Episode statistics RPC ────────────────────────────────────────────
-- Returns counts that live in separate engagement tables plus the play
-- counter + duration. SECURITY DEFINER so any signed-in user can read the
-- aggregate numbers without direct table access.
CREATE OR REPLACE FUNCTION public.get_episode_stats(p_episode_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_row public.episodes%ROWTYPE;
  v_likes bigint;
  v_comments bigint;
  v_downloads bigint;
  v_bookmarks bigint;
BEGIN
  SELECT * INTO v_row FROM public.episodes WHERE "Id" = p_episode_id;
  IF v_row."Id" IS NULL THEN RETURN NULL; END IF;

  SELECT count(*) INTO v_likes
  FROM public.likes
  WHERE content_type = 'episode' AND content_id = p_episode_id;

  SELECT count(*) INTO v_comments
  FROM public.comments WHERE episode_id = p_episode_id;

  SELECT count(*) INTO v_downloads
  FROM public.episode_downloads WHERE episode_id = p_episode_id;

  SELECT count(*) INTO v_bookmarks
  FROM public.bookmarks
  WHERE content_type = 'episode' AND content_id = p_episode_id;

  RETURN jsonb_build_object(
    'episode_id', v_row."Id",
    'public_id', v_row."PublicId",
    'title', v_row."Title",
    'plays', v_row."PlayCount",
    'likes', v_likes,
    'comments', v_comments,
    'downloads', v_downloads,
    'bookmarks', v_bookmarks,
    'duration_seconds', extract(epoch from v_row."Duration")::int,
    'published_at', v_row."PublishedAt",
    'status', v_row."Status"
  );
END;
$$;

-- ── 3. Grants ────────────────────────────────────────────────────────────
GRANT EXECUTE ON FUNCTION public.get_episode_stats(uuid) TO anon, authenticated;

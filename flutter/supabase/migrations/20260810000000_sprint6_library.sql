-- EcoCast Sprint 6: Library (personal media hub).
--
-- Adds the server-side operations the Library needs that were missing:
--   • delete_listening_history_entry  – remove one history row (owner)
--   • clear_listening_history         – wipe the listener's history (owner)
--   • duplicate_playlist              – deep-copy a playlist + its items (owner)
-- plus missing indexes for Library hot paths and realtime publication for
-- the download / bookmark engagement tables so the Library stays live.

-- ── 1. Delete a single history entry ─────────────────────────────────────
-- Deletes the listener's row for one episode (addressed by its app-facing
-- PublicId). Owner-only; safe to call with an unknown episode (no-op).
CREATE OR REPLACE FUNCTION public.delete_listening_history_entry(
  p_episode_public_id bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_episode_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  END IF;

  SELECT "Id" INTO v_episode_id
  FROM public.episodes
  WHERE "PublicId" = p_episode_public_id;

  IF v_episode_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'episode_not_found');
  END IF;

  DELETE FROM public.listening_history
  WHERE user_id = v_uid AND episode_id = v_episode_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.delete_listening_history_entry(bigint) FROM public;
GRANT EXECUTE ON FUNCTION public.delete_listening_history_entry(bigint) TO authenticated;

-- ── 2. Clear the listener's entire history ───────────────────────────────
CREATE OR REPLACE FUNCTION public.clear_listening_history()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  END IF;

  DELETE FROM public.listening_history WHERE user_id = v_uid;

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.clear_listening_history() FROM public;
GRANT EXECUTE ON FUNCTION public.clear_listening_history() TO authenticated;

-- ── 3. Duplicate a playlist (deep copy, owner-only) ──────────────────────
-- Copies the playlist row (name gets a " (copy)" suffix, visibility and
-- collaboration flags preserved) and clones every item with the same order.
CREATE OR REPLACE FUNCTION public.duplicate_playlist(
  p_playlist_public_id bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_source_id uuid;
  v_new_id uuid;
  v_new_public_id bigint;
  v_position int := 0;
  v_name text;
  v_description text;
  v_is_public boolean;
  v_is_collaborative boolean;
  v_color_hex text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  END IF;

  SELECT id, name, description, is_public, is_collaborative, color_hex
    INTO v_source_id, v_name, v_description, v_is_public, v_is_collaborative, v_color_hex
  FROM public.playlists
  WHERE "PublicId" = p_playlist_public_id;

  IF v_source_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'playlist_not_found');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.playlists WHERE id = v_source_id AND user_id = v_uid
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_owner');
  END IF;

  INSERT INTO public.playlists
    (user_id, name, description, is_public, is_collaborative, color_hex)
  VALUES (
    v_uid,
    substring(v_name || ' (copy)' FROM 1 FOR 60),
    v_description,
    v_is_public,
    v_is_collaborative,
    v_color_hex
  )
  RETURNING id, "PublicId" INTO v_new_id, v_new_public_id;

  INSERT INTO public.playlist_items (playlist_id, episode_id, position)
  SELECT v_new_id, episode_id, position
  FROM public.playlist_items
  WHERE playlist_id = v_source_id
  ORDER BY position;

  RETURN jsonb_build_object('ok', true, 'playlist_id', v_new_public_id);
END;
$$;

REVOKE ALL ON FUNCTION public.duplicate_playlist(bigint) FROM public;
GRANT EXECUTE ON FUNCTION public.duplicate_playlist(bigint) TO authenticated;

-- ── 4. Missing indexes for Library hot paths ─────────────────────────────
-- Bookmark feed: getBookmarkedPodcasts filters by (user_id, content_type).
CREATE INDEX IF NOT EXISTS idx_bookmarks_user_content
  ON public.bookmarks (user_id, content_type, created_at DESC);

-- Download feed: getDownloadedEpisodes filters by user_id.
-- (The composite PK (user_id, episode_id) already covers the leading
-- user_id lookups; this adds created_at ordering for the Downloads rail.)
CREATE INDEX IF NOT EXISTS idx_downloads_user_created
  ON public.episode_downloads (user_id, downloaded_at DESC);

-- ── 5. Realtime publication for Library engagement tables ────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'episode_downloads') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.episode_downloads;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'bookmarks') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.bookmarks;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'playlists') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.playlists;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'playlist_items') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.playlist_items;
    END IF;
  END IF;
END;
$$;

-- EcoCast: playlist system.
--
-- Three tables:
--   • playlists          – user-created collections (public/private/collaborative)
--   • playlist_items     – ordered episodes inside a playlist
--   • playlist_followers – follows (and, for collaborative playlists, members)
--
-- New tables use the snake_case convention (mirrors payout_methods /
-- live_speaker_requests). The app-facing integer id is a `PublicId` identity
-- column (same pattern as podcasts / episodes / live_audio_rooms).
--
-- RLS: playlists are owner-scoped for writes; public playlists are readable
-- by everyone. Items are editable by the owner (or by followers when the
-- playlist is collaborative). Follows are owner-scoped.

-- ── 1. Playlists ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.playlists (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  "PublicId" bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
  user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  is_public boolean NOT NULL DEFAULT true,
  is_collaborative boolean NOT NULL DEFAULT false,
  artwork_url text,
  color_hex text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.playlists IS
  'User-created episode collections. Writes are owner-scoped; public playlists are readable by everyone.';

-- ── 2. Playlist items (ordered episodes) ────────────────────────────────
CREATE TABLE IF NOT EXISTS public.playlist_items (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  playlist_id uuid NOT NULL REFERENCES public.playlists (id) ON DELETE CASCADE,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  position integer NOT NULL DEFAULT 0,
  added_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (playlist_id, episode_id)
);

CREATE INDEX IF NOT EXISTS playlist_items_playlist_idx
  ON public.playlist_items (playlist_id, position);

-- ── 3. Playlist followers / members ─────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.playlist_followers (
  playlist_id uuid NOT NULL REFERENCES public.playlists (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (playlist_id, user_id)
);

-- ── 4. Row-Level Security ───────────────────────────────────────────────

ALTER TABLE public.playlists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.playlist_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.playlist_followers ENABLE ROW LEVEL SECURITY;

-- Playlists: everyone can read public playlists; only the owner can write.
CREATE POLICY playlists_select ON public.playlists
  FOR SELECT
  USING (is_public OR user_id = auth.uid());

CREATE POLICY playlists_insert ON public.playlists
  FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY playlists_update ON public.playlists
  FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY playlists_delete ON public.playlists
  FOR DELETE
  USING (user_id = auth.uid());

-- Items: readable whenever the playlist is readable; editable by the owner
-- or, for collaborative playlists, by followers of the playlist.
CREATE POLICY playlist_items_select ON public.playlist_items
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.playlists p
      WHERE p.id = playlist_id AND (p.is_public OR p.user_id = auth.uid())
    )
  );

CREATE POLICY playlist_items_write ON public.playlist_items
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.playlists p
      WHERE p.id = playlist_id
        AND (
          p.user_id = auth.uid()
          OR (
            p.is_collaborative
            AND EXISTS (
              SELECT 1 FROM public.playlist_followers f
              WHERE f.playlist_id = p.id AND f.user_id = auth.uid()
            )
          )
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.playlists p
      WHERE p.id = playlist_id
        AND (
          p.user_id = auth.uid()
          OR (
            p.is_collaborative
            AND EXISTS (
              SELECT 1 FROM public.playlist_followers f
              WHERE f.playlist_id = p.id AND f.user_id = auth.uid()
            )
          )
        )
    )
  );

-- Follows: anyone who can see a playlist can follow it; rows are owner-scoped.
CREATE POLICY playlist_followers_select ON public.playlist_followers
  FOR SELECT
  USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.playlists p
      WHERE p.id = playlist_id AND (p.is_public OR p.user_id = auth.uid())
    )
  );

CREATE POLICY playlist_followers_insert ON public.playlist_followers
  FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY playlist_followers_delete ON public.playlist_followers
  FOR DELETE
  USING (user_id = auth.uid());

-- ── 5. Atomic reorder RPC ───────────────────────────────────────────────
-- Reorders the playlist items to match the given array of episode PublicIds
-- (app-facing ids). Owner-only. Returns the new ordering for confirmation.
CREATE OR REPLACE FUNCTION public.reorder_playlist_items(
  p_playlist_public_id bigint,
  p_episode_public_ids bigint[]
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_playlist_id uuid;
  v_position int := 0;
  v_episode_id uuid;
  v_reordered jsonb := '[]'::jsonb;
BEGIN
  SELECT id INTO v_playlist_id
  FROM public.playlists
  WHERE "PublicId" = p_playlist_public_id;

  IF v_playlist_id IS NULL THEN
    RAISE EXCEPTION 'playlist not found';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.playlists
    WHERE id = v_playlist_id AND user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'only the playlist owner can reorder items';
  END IF;

  FOR v_episode_id IN
    SELECT e."Id"
    FROM unnest(p_episode_public_ids) WITH ORDINALITY AS t(pid, ord)
    JOIN public.episodes e ON e."PublicId" = t.pid
    ORDER BY t.ord
  LOOP
    UPDATE public.playlist_items
    SET position = v_position
    WHERE playlist_id = v_playlist_id AND episode_id = v_episode_id;
    v_position := v_position + 1;
  END LOOP;

  SELECT COALESCE(jsonb_agg(e."PublicId" ORDER BY i.position), '[]'::jsonb)
  INTO v_reordered
  FROM public.playlist_items i
  JOIN public.episodes e ON e."Id" = i.episode_id
  WHERE i.playlist_id = v_playlist_id;

  RETURN jsonb_build_object('ok', true, 'episode_ids', v_reordered);
END;
$$;

REVOKE ALL ON FUNCTION public.reorder_playlist_items(bigint, bigint[]) FROM public;
GRANT EXECUTE ON FUNCTION public.reorder_playlist_items(bigint, bigint[]) TO authenticated;

-- ── 6. Sequence + realtime ──────────────────────────────────────────────
GRANT USAGE, SELECT ON SEQUENCE public."playlists_PublicId_seq" TO authenticated;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['playlists'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['playlist_items'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

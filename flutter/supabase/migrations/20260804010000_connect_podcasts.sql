-- ============================================================================
-- EcoCast · Connect Podcasts
-- ----------------------------------------------------------------------------
-- Extends the existing `podcasts` / `episodes` tables (EF-style, PascalCase
-- columns) with status + scheduling support and public ids, adds the social /
-- engagement tables (follows, bookmarks, likes, comments, downloads, listening
-- history), Supabase Storage buckets for cover/banner/audio/thumbnails, and
-- RLS policies. Repository-layer only — no UI changes.
-- ============================================================================

-- ── 1. Public ids for app-facing integer ids (UI uses int ids) ─────────────
ALTER TABLE public.podcasts
  ADD COLUMN IF NOT EXISTS "PublicId" bigint GENERATED ALWAYS AS IDENTITY UNIQUE;
ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "PublicId" bigint GENERATED ALWAYS AS IDENTITY UNIQUE;

-- ── 2. Podcast status + scheduling ─────────────────────────────────────────
ALTER TABLE public.podcasts
  ADD COLUMN IF NOT EXISTS "Subtitle" text,
  ADD COLUMN IF NOT EXISTS "Status" text NOT NULL DEFAULT 'published'
    CHECK ("Status" IN ('draft', 'published', 'scheduled')),
  ADD COLUMN IF NOT EXISTS "ScheduledFor" timestamptz,
  ADD COLUMN IF NOT EXISTS "PublishedAt" timestamptz,
  ADD COLUMN IF NOT EXISTS "IsExplicit" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "Tags" text[] NOT NULL DEFAULT '{}';

ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "ScheduledFor" timestamptz,
  ADD COLUMN IF NOT EXISTS "Tags" text[] NOT NULL DEFAULT '{}';

-- ── 3. Engagement tables (all reference the existing uuid PKs) ─────────────
CREATE TABLE IF NOT EXISTS public.podcast_follows (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  podcast_id uuid NOT NULL REFERENCES public.podcasts ("Id") ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, podcast_id)
);

CREATE TABLE IF NOT EXISTS public.bookmarks (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  content_type text NOT NULL CHECK (content_type IN ('podcast', 'episode')),
  content_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, content_type, content_id)
);

CREATE TABLE IF NOT EXISTS public.likes (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  content_type text NOT NULL CHECK (content_type IN ('podcast', 'episode')),
  content_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, content_type, content_id)
);

CREATE TABLE IF NOT EXISTS public.comments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  body text NOT NULL,
  likes_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.comment_likes (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  comment_id bigint NOT NULL REFERENCES public.comments (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, comment_id)
);

CREATE TABLE IF NOT EXISTS public.episode_downloads (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  downloaded_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, episode_id)
);

CREATE TABLE IF NOT EXISTS public.listening_history (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  podcast_id uuid NOT NULL REFERENCES public.podcasts ("Id") ON DELETE CASCADE,
  position_seconds integer NOT NULL DEFAULT 0,
  duration_seconds integer NOT NULL DEFAULT 0,
  progress double precision NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, episode_id)
);

-- Indexes for the feed queries.
CREATE INDEX IF NOT EXISTS idx_podcasts_public ON public.podcasts ("IsPublic", "Status", "TotalPlays" DESC);
CREATE INDEX IF NOT EXISTS idx_episodes_podcast_public ON public.episodes ("PodcastId", "IsPublished");
CREATE INDEX IF NOT EXISTS idx_history_user_updated ON public.listening_history (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_comments_episode ON public.comments (episode_id, created_at DESC);

-- ── 4. RPCs ─────────────────────────────────────────────────────────────────
-- Records a play: bumps counters + upserts listening history (continue
-- listening / history feed).
CREATE OR REPLACE FUNCTION public.record_play(
  p_episode_id uuid,
  p_position_seconds integer DEFAULT 0,
  p_duration_seconds integer DEFAULT 0
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_podcast_id uuid;
  v_uid uuid := auth.uid();
BEGIN
  SELECT "PodcastId" INTO v_podcast_id
  FROM public.episodes WHERE "Id" = p_episode_id;
  IF v_podcast_id IS NULL THEN RETURN; END IF;

  UPDATE public.episodes
  SET "PlayCount" = "PlayCount" + 1, "UpdatedAt" = now()
  WHERE "Id" = p_episode_id;
  UPDATE public.podcasts
  SET "TotalPlays" = "TotalPlays" + 1, "UpdatedAt" = now()
  WHERE "Id" = v_podcast_id;

  IF v_uid IS NOT NULL THEN
    INSERT INTO public.listening_history
      (user_id, episode_id, podcast_id, position_seconds, duration_seconds, progress, updated_at)
    VALUES (
      v_uid, p_episode_id, v_podcast_id,
      p_position_seconds, p_duration_seconds,
      CASE WHEN p_duration_seconds > 0
        THEN least(p_position_seconds::double precision / p_duration_seconds, 1.0)
        ELSE 0 END,
      now()
    )
    ON CONFLICT (user_id, episode_id) DO UPDATE SET
      position_seconds = EXCLUDED.position_seconds,
      duration_seconds = EXCLUDED.duration_seconds,
      progress = EXCLUDED.progress,
      updated_at = now();
  END IF;
END;
$$;

-- Toggles a comment like and keeps `comments.likes_count` in sync.
CREATE OR REPLACE FUNCTION public.toggle_comment_like(p_comment_id bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_liked boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT EXISTS (
    SELECT 1 FROM public.comment_likes
    WHERE user_id = v_uid AND comment_id = p_comment_id
  ) INTO v_liked;

  IF v_liked THEN
    DELETE FROM public.comment_likes
    WHERE user_id = v_uid AND comment_id = p_comment_id;
    UPDATE public.comments SET likes_count = greatest(likes_count - 1, 0)
    WHERE id = p_comment_id;
  ELSE
    INSERT INTO public.comment_likes (user_id, comment_id)
    VALUES (v_uid, p_comment_id);
    UPDATE public.comments SET likes_count = likes_count + 1
    WHERE id = p_comment_id;
  END IF;
  RETURN NOT v_liked;
END;
$$;

-- ── 5. Storage buckets ──────────────────────────────────────────────────────
INSERT INTO storage.buckets (id, name, public)
VALUES ('covers', 'covers', true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO storage.buckets (id, name, public)
VALUES ('banners', 'banners', true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO storage.buckets (id, name, public)
VALUES ('thumbnails', 'thumbnails', true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO storage.buckets (id, name, public)
VALUES ('audio', 'audio', false)
ON CONFLICT (id) DO NOTHING;

-- ── 6. RLS: podcasts / episodes ────────────────────────────────────────────
ALTER TABLE public.podcasts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episodes ENABLE ROW LEVEL SECURITY;

-- Published content is public; drafts/scheduled are creator-only.
DROP POLICY IF EXISTS "podcasts_select_public" ON public.podcasts;
CREATE POLICY "podcasts_select_public" ON public.podcasts
  FOR SELECT TO anon, authenticated
  USING ("Status" = 'published' OR "CreatorId" = auth.uid());
DROP POLICY IF EXISTS "podcasts_insert_own" ON public.podcasts;
CREATE POLICY "podcasts_insert_own" ON public.podcasts
  FOR INSERT TO authenticated
  WITH CHECK ("CreatorId" = auth.uid());
DROP POLICY IF EXISTS "podcasts_update_own" ON public.podcasts;
CREATE POLICY "podcasts_update_own" ON public.podcasts
  FOR UPDATE TO authenticated
  USING ("CreatorId" = auth.uid())
  WITH CHECK ("CreatorId" = auth.uid());
DROP POLICY IF EXISTS "podcasts_delete_own" ON public.podcasts;
CREATE POLICY "podcasts_delete_own" ON public.podcasts
  FOR DELETE TO authenticated
  USING ("CreatorId" = auth.uid());

DROP POLICY IF EXISTS "episodes_select_public" ON public.episodes;
CREATE POLICY "episodes_select_public" ON public.episodes
  FOR SELECT TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId"
        AND (p."Status" = 'published' OR p."CreatorId" = auth.uid())
    )
  );
DROP POLICY IF EXISTS "episodes_insert_own" ON public.episodes;
CREATE POLICY "episodes_insert_own" ON public.episodes
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = auth.uid()
    )
  );
DROP POLICY IF EXISTS "episodes_update_own" ON public.episodes;
CREATE POLICY "episodes_update_own" ON public.episodes
  FOR UPDATE TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = auth.uid()
    )
  );
DROP POLICY IF EXISTS "episodes_delete_own" ON public.episodes;
CREATE POLICY "episodes_delete_own" ON public.episodes
  FOR DELETE TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = auth.uid()
    )
  );

-- ── 7. RLS: engagement tables (owner-only) ─────────────────────────────────
ALTER TABLE public.podcast_follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookmarks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_downloads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.listening_history ENABLE ROW LEVEL SECURITY;

-- podcast_follows: owner manages; public read for follower counts.
DROP POLICY IF EXISTS "podcast_follows_select_public" ON public.podcast_follows;
CREATE POLICY "podcast_follows_select_public" ON public.podcast_follows
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "podcast_follows_insert_own" ON public.podcast_follows;
CREATE POLICY "podcast_follows_insert_own" ON public.podcast_follows
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "podcast_follows_delete_own" ON public.podcast_follows;
CREATE POLICY "podcast_follows_delete_own" ON public.podcast_follows
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- bookmarks: private, owner only.
DROP POLICY IF EXISTS "bookmarks_select_own" ON public.bookmarks;
CREATE POLICY "bookmarks_select_own" ON public.bookmarks
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "bookmarks_insert_own" ON public.bookmarks;
CREATE POLICY "bookmarks_insert_own" ON public.bookmarks
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "bookmarks_delete_own" ON public.bookmarks;
CREATE POLICY "bookmarks_delete_own" ON public.bookmarks
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- likes: public read for counts, owner writes.
DROP POLICY IF EXISTS "likes_select_public" ON public.likes;
CREATE POLICY "likes_select_public" ON public.likes
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "likes_insert_own" ON public.likes;
CREATE POLICY "likes_insert_own" ON public.likes
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "likes_delete_own" ON public.likes;
CREATE POLICY "likes_delete_own" ON public.likes
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- comments: public read, owner writes.
DROP POLICY IF EXISTS "comments_select_public" ON public.comments;
CREATE POLICY "comments_select_public" ON public.comments
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "comments_insert_own" ON public.comments;
CREATE POLICY "comments_insert_own" ON public.comments
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "comments_update_own" ON public.comments;
CREATE POLICY "comments_update_own" ON public.comments
  FOR UPDATE TO authenticated USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "comments_delete_own" ON public.comments;
CREATE POLICY "comments_delete_own" ON public.comments
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- comment_likes: owner only.
DROP POLICY IF EXISTS "comment_likes_select_own" ON public.comment_likes;
CREATE POLICY "comment_likes_select_own" ON public.comment_likes
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "comment_likes_insert_own" ON public.comment_likes;
CREATE POLICY "comment_likes_insert_own" ON public.comment_likes
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "comment_likes_delete_own" ON public.comment_likes;
CREATE POLICY "comment_likes_delete_own" ON public.comment_likes
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- episode_downloads: owner only.
DROP POLICY IF EXISTS "episode_downloads_select_own" ON public.episode_downloads;
CREATE POLICY "episode_downloads_select_own" ON public.episode_downloads
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "episode_downloads_insert_own" ON public.episode_downloads;
CREATE POLICY "episode_downloads_insert_own" ON public.episode_downloads
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "episode_downloads_delete_own" ON public.episode_downloads;
CREATE POLICY "episode_downloads_delete_own" ON public.episode_downloads
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- listening_history: owner only.
DROP POLICY IF EXISTS "listening_history_select_own" ON public.listening_history;
CREATE POLICY "listening_history_select_own" ON public.listening_history
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "listening_history_insert_own" ON public.listening_history;
CREATE POLICY "listening_history_insert_own" ON public.listening_history
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "listening_history_update_own" ON public.listening_history;
CREATE POLICY "listening_history_update_own" ON public.listening_history
  FOR UPDATE TO authenticated USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "listening_history_delete_own" ON public.listening_history;
CREATE POLICY "listening_history_delete_own" ON public.listening_history
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- ── 8. Storage RLS ─────────────────────────────────────────────────────────
-- Public buckets: covers / banners / thumbnails — everyone can read,
-- authenticated users write to their own folder (`<uid>/...`).
DROP POLICY IF EXISTS "covers_select_public" ON storage.objects;
CREATE POLICY "covers_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'covers');
DROP POLICY IF EXISTS "covers_insert_own" ON storage.objects;
CREATE POLICY "covers_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "covers_update_own" ON storage.objects;
CREATE POLICY "covers_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "covers_delete_own" ON storage.objects;
CREATE POLICY "covers_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "banners_select_public" ON storage.objects;
CREATE POLICY "banners_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'banners');
DROP POLICY IF EXISTS "banners_insert_own" ON storage.objects;
CREATE POLICY "banners_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'banners' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "banners_update_own" ON storage.objects;
CREATE POLICY "banners_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'banners' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "banners_delete_own" ON storage.objects;
CREATE POLICY "banners_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'banners' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "thumbnails_select_public" ON storage.objects;
CREATE POLICY "thumbnails_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'thumbnails');
DROP POLICY IF EXISTS "thumbnails_insert_own" ON storage.objects;
CREATE POLICY "thumbnails_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'thumbnails' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "thumbnails_update_own" ON storage.objects;
CREATE POLICY "thumbnails_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'thumbnails' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "thumbnails_delete_own" ON storage.objects;
CREATE POLICY "thumbnails_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'thumbnails' AND (storage.foldername(name))[1] = auth.uid()::text);

-- Audio bucket: private — any signed-in user can stream, creator writes.
DROP POLICY IF EXISTS "audio_select_authenticated" ON storage.objects;
CREATE POLICY "audio_select_authenticated" ON storage.objects
  FOR SELECT TO authenticated USING (bucket_id = 'audio');
DROP POLICY IF EXISTS "audio_insert_own" ON storage.objects;
CREATE POLICY "audio_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "audio_update_own" ON storage.objects;
CREATE POLICY "audio_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);
DROP POLICY IF EXISTS "audio_delete_own" ON storage.objects;
CREATE POLICY "audio_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);

-- ── 9. Grants ──────────────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.podcasts TO authenticated;
GRANT SELECT ON public.podcasts TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.episodes TO authenticated;
GRANT SELECT ON public.episodes TO anon;
GRANT SELECT, INSERT, DELETE ON public.podcast_follows TO authenticated;
GRANT SELECT ON public.podcast_follows TO anon;
GRANT SELECT, INSERT, DELETE ON public.bookmarks TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.likes TO authenticated;
GRANT SELECT ON public.likes TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.comments TO authenticated;
GRANT SELECT ON public.comments TO anon;
GRANT SELECT, INSERT, DELETE ON public.comment_likes TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.episode_downloads TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.listening_history TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_play(uuid, integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_comment_like(bigint) TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.comments_id_seq, public.bookmarks_id_seq,
  public.likes_id_seq TO authenticated;

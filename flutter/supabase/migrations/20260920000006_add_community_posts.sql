-- ═══════════════════════════════════════════════════════════════════════
-- Community section (Podbean 2025 §37) — a microblog feed inside the Live
-- tab. Creators post text / images / episode links / live promos / polls;
-- listeners like and reply.
-- ═══════════════════════════════════════════════════════════════════════

CREATE TABLE IF NOT EXISTS public.community_posts (
  id           uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  author_id    uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  post_type    text NOT NULL DEFAULT 'text'
               CHECK (post_type IN ('text', 'image', 'episode', 'live', 'poll')),
  body         text,
  image_url    text,
  episode_id   uuid REFERENCES public.episodes ("Id") ON DELETE SET NULL,
  room_id      bigint REFERENCES public.live_audio_rooms ("PublicId") ON DELETE SET NULL,
  poll_options jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_pinned    boolean NOT NULL DEFAULT false,
  like_count   integer NOT NULL DEFAULT 0,
  reply_count  integer NOT NULL DEFAULT 0,
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_community_posts_created
  ON public.community_posts (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_community_posts_author
  ON public.community_posts (author_id);

CREATE TABLE IF NOT EXISTS public.community_post_likes (
  post_id    uuid NOT NULL REFERENCES public.community_posts (id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (post_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.community_post_replies (
  id         uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  post_id    uuid NOT NULL REFERENCES public.community_posts (id) ON DELETE CASCADE,
  author_id  uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  body       text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_community_replies_post
  ON public.community_post_replies (post_id, created_at);

-- ── RLS ─────────────────────────────────────────────────────────────────
ALTER TABLE public.community_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_post_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_post_replies ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Community posts are publicly readable" ON public.community_posts;
CREATE POLICY "Community posts are publicly readable"
  ON public.community_posts FOR SELECT USING (true);

DROP POLICY IF EXISTS "Authenticated users create own posts" ON public.community_posts;
CREATE POLICY "Authenticated users create own posts"
  ON public.community_posts FOR INSERT
  WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Authors manage own posts" ON public.community_posts;
CREATE POLICY "Authors manage own posts"
  ON public.community_posts FOR UPDATE
  USING (auth.uid() = author_id);

DROP POLICY IF EXISTS "Authors delete own posts" ON public.community_posts;
CREATE POLICY "Authors delete own posts"
  ON public.community_posts FOR DELETE
  USING (auth.uid() = author_id);

DROP POLICY IF EXISTS "Community likes are publicly readable" ON public.community_post_likes;
CREATE POLICY "Community likes are publicly readable"
  ON public.community_post_likes FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users manage own likes" ON public.community_post_likes;
CREATE POLICY "Users manage own likes"
  ON public.community_post_likes FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Community replies are publicly readable" ON public.community_post_replies;
CREATE POLICY "Community replies are publicly readable"
  ON public.community_post_replies FOR SELECT USING (true);

DROP POLICY IF EXISTS "Authenticated users create own replies" ON public.community_post_replies;
CREATE POLICY "Authenticated users create own replies"
  ON public.community_post_replies FOR INSERT
  WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Authors delete own replies" ON public.community_post_replies;
CREATE POLICY "Authors delete own replies"
  ON public.community_post_replies FOR DELETE
  USING (auth.uid() = author_id);

-- ── Denormalised counters ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.community_like_counter()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.community_posts
    SET like_count = like_count + 1, updated_at = now()
    WHERE id = NEW.post_id;
    RETURN NEW;
  ELSE
    UPDATE public.community_posts
    SET like_count = GREATEST(like_count - 1, 0), updated_at = now()
    WHERE id = OLD.post_id;
    RETURN OLD;
  END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_community_like_counter ON public.community_post_likes;
CREATE TRIGGER trg_community_like_counter
  AFTER INSERT OR DELETE ON public.community_post_likes
  FOR EACH ROW EXECUTE FUNCTION public.community_like_counter();

CREATE OR REPLACE FUNCTION public.community_reply_counter()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.community_posts
    SET reply_count = reply_count + 1, updated_at = now()
    WHERE id = NEW.post_id;
    RETURN NEW;
  ELSE
    UPDATE public.community_posts
    SET reply_count = GREATEST(reply_count - 1, 0), updated_at = now()
    WHERE id = OLD.post_id;
    RETURN OLD;
  END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_community_reply_counter ON public.community_post_replies;
CREATE TRIGGER trg_community_reply_counter
  AFTER INSERT OR DELETE ON public.community_post_replies
  FOR EACH ROW EXECUTE FUNCTION public.community_reply_counter();

-- ── Realtime ────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.community_posts;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.community_post_likes;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.community_post_replies;
  END IF;
EXCEPTION WHEN duplicate_object THEN
  NULL; -- already a member of the publication
END;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT ON public.community_posts TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.community_posts TO authenticated;
GRANT ALL ON public.community_posts TO service_role;
GRANT SELECT ON public.community_post_likes TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.community_post_likes TO authenticated;
GRANT ALL ON public.community_post_likes TO service_role;
GRANT SELECT ON public.community_post_replies TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.community_post_replies TO authenticated;
GRANT ALL ON public.community_post_replies TO service_role;

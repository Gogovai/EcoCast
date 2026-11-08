-- APPLIED to production Supabase in 20261107064155. Restore seven compatible feature-parity tables missing
-- despite recorded migration 20260907000000. The other missing tables, super_chats and fan_clubs, require
-- separate designs (financial-security and modern tier compatibility). This script intentionally skips
-- fan_club_members, whose live UUID/tier schema is NOT the old bigint schema.
-- DDL was syntax-validated in an explicit rolled-back production transaction before apply;\n-- all seven tables were verified RLS-enabled after migration. Authenticated\n-- end-to-end policy tests are still required in VS Code/staging.

CREATE TABLE IF NOT EXISTS public.podcast_folders (
  id bigserial PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_podcast_folders_user ON public.podcast_folders(user_id);
ALTER TABLE public.podcast_folders ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS podcast_folders_owner ON public.podcast_folders;
CREATE POLICY podcast_folders_owner ON public.podcast_folders FOR ALL TO authenticated
USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
REVOKE ALL ON public.podcast_folders FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.podcast_folders TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.podcast_folders_id_seq TO authenticated;

CREATE TABLE IF NOT EXISTS public.podcast_folder_items (
  id bigserial PRIMARY KEY,
  folder_id bigint NOT NULL REFERENCES public.podcast_folders(id) ON DELETE CASCADE,
  podcast_id uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  added_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(folder_id, podcast_id)
);
CREATE INDEX IF NOT EXISTS idx_folder_items_folder ON public.podcast_folder_items(folder_id);
CREATE INDEX IF NOT EXISTS idx_folder_items_podcast ON public.podcast_folder_items(podcast_id);
ALTER TABLE public.podcast_folder_items ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS podcast_folder_items_owner ON public.podcast_folder_items;
CREATE POLICY podcast_folder_items_owner ON public.podcast_folder_items FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.podcast_folders f WHERE f.id=folder_id AND f.user_id=(SELECT auth.uid())))
WITH CHECK (EXISTS (SELECT 1 FROM public.podcast_folders f WHERE f.id=folder_id AND f.user_id=(SELECT auth.uid())));
REVOKE ALL ON public.podcast_folder_items FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.podcast_folder_items TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.podcast_folder_items_id_seq TO authenticated;

CREATE TABLE IF NOT EXISTS public.episode_chapters (
  id bigserial PRIMARY KEY,
  episode_id uuid NOT NULL REFERENCES public.episodes("Id") ON DELETE CASCADE,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 300),
  start_seconds integer NOT NULL DEFAULT 0 CHECK(start_seconds >= 0),
  end_seconds integer CHECK(end_seconds IS NULL OR end_seconds >= start_seconds),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_chapters_episode ON public.episode_chapters(episode_id);
ALTER TABLE public.episode_chapters ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS episode_chapters_read_published ON public.episode_chapters;
CREATE POLICY episode_chapters_read_published ON public.episode_chapters FOR SELECT TO anon,authenticated
USING (EXISTS (SELECT 1 FROM public.episodes e WHERE e."Id"=episode_id AND e."IsPublished"=true AND e."Status"='published'));
DROP POLICY IF EXISTS episode_chapters_creator_manage ON public.episode_chapters;
CREATE POLICY episode_chapters_creator_manage ON public.episode_chapters FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.episodes e JOIN public.podcasts p ON p."Id"=e."PodcastId"
              WHERE e."Id"=episode_id AND p."CreatorId"=(SELECT auth.uid())))
WITH CHECK (EXISTS (SELECT 1 FROM public.episodes e JOIN public.podcasts p ON p."Id"=e."PodcastId"
                  WHERE e."Id"=episode_id AND p."CreatorId"=(SELECT auth.uid())));
REVOKE ALL ON public.episode_chapters FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.episode_chapters TO anon,authenticated;
GRANT INSERT,UPDATE,DELETE ON public.episode_chapters TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.episode_chapters_id_seq TO authenticated;

CREATE TABLE IF NOT EXISTS public.podcast_comments (
  id bigserial PRIMARY KEY,
  podcast_id uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  text text NOT NULL CHECK(length(btrim(text)) BETWEEN 1 AND 3000),
  parent_id bigint REFERENCES public.podcast_comments(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_comments_podcast ON public.podcast_comments(podcast_id);
CREATE INDEX IF NOT EXISTS idx_comments_user ON public.podcast_comments(user_id);
CREATE INDEX IF NOT EXISTS idx_comments_parent ON public.podcast_comments(parent_id);
ALTER TABLE public.podcast_comments ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS podcast_comments_read ON public.podcast_comments;
CREATE POLICY podcast_comments_read ON public.podcast_comments FOR SELECT TO anon,authenticated
USING (EXISTS (SELECT 1 FROM public.podcasts p WHERE p."Id"=podcast_id AND p."Status"='published'));
DROP POLICY IF EXISTS podcast_comments_insert_own ON public.podcast_comments;
CREATE POLICY podcast_comments_insert_own ON public.podcast_comments FOR INSERT TO authenticated
WITH CHECK (
  user_id=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.podcasts p
              WHERE p."Id"=podcast_id AND p."Status"='published')
  AND (parent_id IS NULL OR EXISTS (
    SELECT 1 FROM public.podcast_comments parent
    WHERE parent.id=parent_id AND parent.podcast_id=podcast_id
  ))
);
DROP POLICY IF EXISTS podcast_comments_update_own ON public.podcast_comments;
CREATE POLICY podcast_comments_update_own ON public.podcast_comments FOR UPDATE TO authenticated
USING (user_id=(SELECT auth.uid()))
WITH CHECK (
  user_id=(SELECT auth.uid())
  AND (parent_id IS NULL OR EXISTS (
    SELECT 1 FROM public.podcast_comments parent
    WHERE parent.id=parent_id AND parent.podcast_id=podcast_id
  ))
);
DROP POLICY IF EXISTS podcast_comments_delete_own ON public.podcast_comments;
CREATE POLICY podcast_comments_delete_own ON public.podcast_comments FOR DELETE TO authenticated
USING (user_id=(SELECT auth.uid()));
REVOKE ALL ON public.podcast_comments FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.podcast_comments TO anon,authenticated;
GRANT INSERT, UPDATE, DELETE ON public.podcast_comments TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.podcast_comments_id_seq TO authenticated;

CREATE TABLE IF NOT EXISTS public.podcast_reviews (
  id bigserial PRIMARY KEY,
  podcast_id uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rating integer NOT NULL CHECK (rating BETWEEN 1 AND 5),
  review text CHECK (review IS NULL OR length(review)<=5000),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(podcast_id,user_id)
);
CREATE INDEX IF NOT EXISTS idx_reviews_podcast ON public.podcast_reviews(podcast_id);
ALTER TABLE public.podcast_reviews ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS podcast_reviews_read ON public.podcast_reviews;
CREATE POLICY podcast_reviews_read ON public.podcast_reviews FOR SELECT TO anon,authenticated
USING (EXISTS(SELECT 1 FROM public.podcasts p WHERE p."Id"=podcast_id AND p."Status"='published'));
DROP POLICY IF EXISTS podcast_reviews_write_own ON public.podcast_reviews;
CREATE POLICY podcast_reviews_write_own ON public.podcast_reviews FOR ALL TO authenticated
USING (user_id=(SELECT auth.uid()))
WITH CHECK (
  user_id=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.podcasts p
              WHERE p."Id"=podcast_id AND p."Status"='published')
);
REVOKE ALL ON public.podcast_reviews FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.podcast_reviews TO anon,authenticated;
GRANT INSERT,UPDATE,DELETE ON public.podcast_reviews TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.podcast_reviews_id_seq TO authenticated;

-- IMPORTANT: fan_clubs is intentionally NOT recreated using the old bigint
-- and jsonb-tier layout. The live fan_club_members table references
-- public.fan_club_tiers(id) (UUID), with no club_id foreign key. A legacy
-- fan_clubs table would be an orphaned, incompatible duplicate of the
-- modern subscription/tier model. Audit the Flutter feature calls and
-- design a compatibility view or modern creator-club table separately.

CREATE TABLE IF NOT EXISTS public.podcast_user_settings (
  id bigserial PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  podcast_id uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  notifications boolean NOT NULL DEFAULT true,
  auto_download boolean NOT NULL DEFAULT false,
  playback_speed double precision,
  skip_intro integer DEFAULT 0,
  skip_outro integer DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(user_id,podcast_id)
);
CREATE INDEX IF NOT EXISTS idx_podcast_settings_user ON public.podcast_user_settings(user_id);
ALTER TABLE public.podcast_user_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS podcast_settings_owner ON public.podcast_user_settings;
CREATE POLICY podcast_settings_owner ON public.podcast_user_settings FOR ALL TO authenticated
USING(user_id=(SELECT auth.uid())) WITH CHECK(user_id=(SELECT auth.uid()));
REVOKE ALL ON public.podcast_user_settings FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.podcast_user_settings TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.podcast_user_settings_id_seq TO authenticated;

CREATE TABLE IF NOT EXISTS public.recordings (
  id bigserial PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL,
  duration integer NOT NULL DEFAULT 0 CHECK (duration >= 0),
  file_url text,
  status text NOT NULL DEFAULT 'draft',
  background_music boolean DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_recordings_user ON public.recordings(user_id);
ALTER TABLE public.recordings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS recordings_owner ON public.recordings;
CREATE POLICY recordings_owner ON public.recordings FOR ALL TO authenticated
USING(user_id=(SELECT auth.uid())) WITH CHECK(user_id=(SELECT auth.uid()));
REVOKE ALL ON public.recordings FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.recordings TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.recordings_id_seq TO authenticated;

-- Staging verification: all seven tables exist, RLS enabled, creator/user
-- isolation holds, private podcasts leak no reviews or chapters, and
-- the contemporary fan_club_members tier schema is untouched.

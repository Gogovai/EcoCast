-- ═══════════════════════════════════════════════════════════════════════
-- Migration: Create missing tables + fix index conflicts
-- Date: 2026-09-19
-- ═══════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────
-- 1. MISSING TABLES
-- ─────────────────────────────────────────────────────────────────────

-- 1a. Live room recordings (referenced in 20260907 but never created)
CREATE TABLE IF NOT EXISTS public.live_room_recordings (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id      uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  host_id      uuid NOT NULL REFERENCES auth.users(id),
  storage_path text NOT NULL,
  duration_ms  integer,
  file_size    bigint,
  status       text NOT NULL DEFAULT 'recording' CHECK (status IN ('recording','processing','ready','failed')),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.live_room_recordings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Recordings are readable by room participants" ON public.live_room_recordings;
CREATE POLICY "Recordings are readable by room participants"
  ON public.live_room_recordings FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.live_room_members m
      WHERE m."RoomId" = live_room_recordings.room_id
        AND m."UserId" = auth.uid()
        AND m."LeftAt" IS NULL
    )
    OR host_id = auth.uid()
  );

DROP POLICY IF EXISTS "Host can manage own recordings" ON public.live_room_recordings;
CREATE POLICY "Host can manage own recordings"
  ON public.live_room_recordings FOR ALL
  USING (host_id = auth.uid())
  WITH CHECK (host_id = auth.uid());

CREATE INDEX IF NOT EXISTS idx_recordings_room ON public.live_room_recordings(room_id);
CREATE INDEX IF NOT EXISTS idx_recordings_host ON public.live_room_recordings(host_id);

-- 1b. Podcast analytics (daily rollup)
CREATE TABLE IF NOT EXISTS public.podcast_analytics (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  podcast_id      uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  date            date NOT NULL,
  total_plays     integer NOT NULL DEFAULT 0,
  unique_listeners integer NOT NULL DEFAULT 0,
  total_downloads integer NOT NULL DEFAULT 0,
  total_minutes   numeric NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE(podcast_id, date)
);

ALTER TABLE public.podcast_analytics ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Analytics readable by podcast owner" ON public.podcast_analytics;
CREATE POLICY "Analytics readable by podcast owner"
  ON public.podcast_analytics FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = podcast_analytics.podcast_id
        AND p."CreatorId" = auth.uid()
    )
  );

DROP POLICY IF EXISTS "System can insert analytics" ON public.podcast_analytics;
DROP POLICY IF EXISTS "System can update analytics" ON public.podcast_analytics;

CREATE INDEX IF NOT EXISTS idx_podcast_analytics_date ON public.podcast_analytics(podcast_id, date DESC);

-- 1c. Episode analytics (daily rollup)
CREATE TABLE IF NOT EXISTS public.episode_analytics (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  episode_id      uuid NOT NULL REFERENCES public.episodes("Id") ON DELETE CASCADE,
  date            date NOT NULL,
  total_plays     integer NOT NULL DEFAULT 0,
  unique_listeners integer NOT NULL DEFAULT 0,
  total_downloads integer NOT NULL DEFAULT 0,
  total_minutes   numeric NOT NULL DEFAULT 0,
  completion_rate numeric,
  created_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE(episode_id, date)
);

ALTER TABLE public.episode_analytics ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Analytics readable by episode owner" ON public.episode_analytics;
CREATE POLICY "Analytics readable by episode owner"
  ON public.episode_analytics FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.episodes e
      JOIN public.podcasts p ON e."PodcastId" = p."Id"
      WHERE e."Id" = episode_analytics.episode_id
        AND p."CreatorId" = auth.uid()
    )
  );

DROP POLICY IF EXISTS "System can insert analytics" ON public.episode_analytics;
DROP POLICY IF EXISTS "System can update analytics" ON public.episode_analytics;

CREATE INDEX IF NOT EXISTS idx_episode_analytics_date ON public.episode_analytics(episode_id, date DESC);

-- 1d. Listening queue (explicit queue beyond history)
CREATE TABLE IF NOT EXISTS public.listening_queue (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  episode_id  uuid NOT NULL REFERENCES public.episodes("Id") ON DELETE CASCADE,
  position    integer NOT NULL DEFAULT 0,
  added_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE(user_id, episode_id)
);

ALTER TABLE public.listening_queue ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can manage own queue" ON public.listening_queue;
CREATE POLICY "Users can manage own queue"
  ON public.listening_queue FOR ALL
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE INDEX IF NOT EXISTS idx_queue_user_position ON public.listening_queue(user_id, position);

-- 1e. Share events (track external sharing)
CREATE TABLE IF NOT EXISTS public.share_events (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  content_type text NOT NULL CHECK (content_type IN ('podcast','episode','live_room','playlist')),
  content_id   uuid NOT NULL,
  platform     text NOT NULL CHECK (platform IN ('copy_link','whatsapp','facebook','twitter','telegram','sms','email','other')),
  created_at   timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.share_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can insert own share events" ON public.share_events;
CREATE POLICY "Users can insert own share events"
  ON public.share_events FOR INSERT
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Admins can view all share events" ON public.share_events;
CREATE POLICY "Admins can view all share events"
  ON public.share_events FOR SELECT
  USING (public.is_admin());

CREATE INDEX IF NOT EXISTS idx_share_events_content ON public.share_events(content_type, content_id);
CREATE INDEX IF NOT EXISTS idx_share_events_created ON public.share_events(created_at DESC);

-- 1f. Referral system
CREATE TABLE IF NOT EXISTS public.referrals (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  referred_id     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  referral_code   text NOT NULL,
  status          text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed','expired')),
  reward_granted  boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  completed_at    timestamptz,
  UNIQUE(referred_id)
);

ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own referrals" ON public.referrals;
CREATE POLICY "Users can view own referrals"
  ON public.referrals FOR SELECT
  USING (referrer_id = auth.uid() OR referred_id = auth.uid());

DROP POLICY IF EXISTS "Users can create referrals" ON public.referrals;
CREATE POLICY "Users can create referrals"
  ON public.referrals FOR INSERT
  WITH CHECK (referrer_id = auth.uid());

DROP POLICY IF EXISTS "System can update referrals" ON public.referrals;

CREATE INDEX IF NOT EXISTS idx_referrals_code ON public.referrals(referral_code);
CREATE INDEX IF NOT EXISTS idx_referrals_referrer ON public.referrals(referrer_id);

-- 1g. Transcriptions
CREATE TABLE IF NOT EXISTS public.transcriptions (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  episode_id  uuid NOT NULL REFERENCES public.episodes("Id") ON DELETE CASCADE,
  language    text NOT NULL DEFAULT 'en',
  status      text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','processing','ready','failed')),
  storage_path text,
  content     jsonb,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE(episode_id, language)
);

ALTER TABLE public.transcriptions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Transcriptions readable by episode viewers" ON public.transcriptions;
CREATE POLICY "Transcriptions readable by episode viewers"
  ON public.transcriptions FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.episodes e
      WHERE e."Id" = transcriptions.episode_id
        AND e."IsPublished" = true
    )
  );

DROP POLICY IF EXISTS "Creators can manage own transcriptions" ON public.transcriptions;
CREATE POLICY "Creators can manage own transcriptions"
  ON public.transcriptions FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.episodes e
      JOIN public.podcasts p ON e."PodcastId" = p."Id"
      WHERE e."Id" = transcriptions.episode_id
        AND p."CreatorId" = auth.uid()
    )
  );

CREATE INDEX IF NOT EXISTS idx_transcriptions_episode ON public.transcriptions(episode_id);

-- 1h. Podcast tags (structured tagging beyond hashtags)
CREATE TABLE IF NOT EXISTS public.podcast_tags (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  podcast_id uuid NOT NULL REFERENCES public.podcasts("Id") ON DELETE CASCADE,
  tag        text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(podcast_id, tag)
);

ALTER TABLE public.podcast_tags ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tags readable by anyone" ON public.podcast_tags;
CREATE POLICY "Tags readable by anyone"
  ON public.podcast_tags FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Podcast owner can manage tags" ON public.podcast_tags;
CREATE POLICY "Podcast owner can manage tags"
  ON public.podcast_tags FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = podcast_tags.podcast_id
        AND p."CreatorId" = auth.uid()
    )
  );

CREATE INDEX IF NOT EXISTS idx_podcast_tags_tag ON public.podcast_tags(tag);
CREATE INDEX IF NOT EXISTS idx_podcast_tags_podcast ON public.podcast_tags(podcast_id);

-- 1i. Episode tags
CREATE TABLE IF NOT EXISTS public.episode_tags (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  episode_id uuid NOT NULL REFERENCES public.episodes("Id") ON DELETE CASCADE,
  tag        text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(episode_id, tag)
);

ALTER TABLE public.episode_tags ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tags readable by anyone" ON public.episode_tags;
CREATE POLICY "Tags readable by anyone"
  ON public.episode_tags FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Episode owner can manage tags" ON public.episode_tags;
CREATE POLICY "Episode owner can manage tags"
  ON public.episode_tags FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.episodes e
      JOIN public.podcasts p ON e."PodcastId" = p."Id"
      WHERE e."Id" = episode_tags.episode_id
        AND p."CreatorId" = auth.uid()
    )
  );

CREATE INDEX IF NOT EXISTS idx_episode_tags_tag ON public.episode_tags(tag);
CREATE INDEX IF NOT EXISTS idx_episode_tags_episode ON public.episode_tags(episode_id);

-- 1j. Bible scripture cache (for Bible Control feature)
CREATE TABLE IF NOT EXISTS public.bible_scripture_cache (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  version      text NOT NULL,        -- KJV, NKJV, NIV, NASB, NLT
  book         text NOT NULL,        -- e.g. "John"
  chapter      integer NOT NULL,
  verse_start  integer NOT NULL,
  verse_end    integer,
  text_content text NOT NULL,
  fetched_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE(version, book, chapter, verse_start)
);

ALTER TABLE public.bible_scripture_cache ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Hosts can insert scriptures" ON public.bible_scripture_cache;
CREATE POLICY "Hosts can insert scriptures"
  ON public.bible_scripture_cache FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Room members can read cached scriptures" ON public.bible_scripture_cache;
CREATE POLICY "Room members can read cached scriptures"
  ON public.bible_scripture_cache FOR SELECT
  USING (true);

CREATE INDEX IF NOT EXISTS idx_bible_cache_lookup ON public.bible_scripture_cache(version, book, chapter, verse_start);
CREATE INDEX IF NOT EXISTS idx_bible_cache_fetched ON public.bible_scripture_cache(fetched_at);

-- 1k. IAP receipt validation
CREATE TABLE IF NOT EXISTS public.iap_receipts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  platform        text NOT NULL CHECK (platform IN ('ios','android')),
  product_id      text NOT NULL,
  receipt_data    text NOT NULL,
  receipt_hash    text NOT NULL,
  status          text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','valid','invalid','expired')),
  purchase_token  text,
  coins_granted   integer NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  validated_at    timestamptz
);

ALTER TABLE public.iap_receipts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own receipts" ON public.iap_receipts;
CREATE POLICY "Users can view own receipts"
  ON public.iap_receipts FOR SELECT
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Users can insert own receipts" ON public.iap_receipts;
CREATE POLICY "Users can insert own receipts"
  ON public.iap_receipts FOR INSERT
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "System can update receipts" ON public.iap_receipts;
CREATE POLICY "System can update receipts"
  ON public.iap_receipts FOR UPDATE
  USING (true);

CREATE INDEX IF NOT EXISTS idx_iap_receipts_user ON public.iap_receipts(user_id);
CREATE INDEX IF NOT EXISTS idx_iap_receipts_hash ON public.iap_receipts(receipt_hash);

-- ─────────────────────────────────────────────────────────────────────
-- 2. FIX INDEX CONFLICTS
-- ─────────────────────────────────────────────────────────────────────

-- 2a. Drop the old idx_comments_episode (subset) — keep the sprint8 version
DROP INDEX IF EXISTS public.idx_comments_episode;

-- 2b. Drop old idx_notifications_user_unread — keep the sprint11 version with partial filter
DROP INDEX IF EXISTS public.idx_notifications_user_unread;

-- 2c. Drop duplicate idx_episodes_podcast_published (keep idx_episodes_podcast_publishedat)
DROP INDEX IF EXISTS public.idx_episodes_podcast_published;

-- 2d. Drop old idx_rooms_status_listeners (keep idx_live_rooms_status_listeners)
DROP INDEX IF EXISTS public.idx_rooms_status_listeners;

-- 2e. Recreate proper composite indexes
CREATE INDEX IF NOT EXISTS idx_comments_episode_created
  ON public.comments(episode_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_user_unread_filtered
  ON public.notifications(user_id, created_at DESC)
  WHERE is_read = false;

-- ─────────────────────────────────────────────────────────────────────
-- 3. BACKFILL live_room_recordings (if live_audio_rooms has recording data)
-- ─────────────────────────────────────────────────────────────────────
-- No backfill needed — recordings are created going forward

-- ═══════════════════════════════════════════════════════════════════════
-- DONE
-- ═══════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_room_recordings TO authenticated;
GRANT ALL ON public.live_room_recordings TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.podcast_analytics TO authenticated;
GRANT ALL ON public.podcast_analytics TO service_role;
REVOKE INSERT, UPDATE ON public.podcast_analytics FROM authenticated, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.episode_analytics TO authenticated;
GRANT ALL ON public.episode_analytics TO service_role;
REVOKE INSERT, UPDATE ON public.episode_analytics FROM authenticated, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.listening_queue TO authenticated;
GRANT ALL ON public.listening_queue TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.share_events TO authenticated;
GRANT ALL ON public.share_events TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.referrals TO authenticated;
GRANT ALL ON public.referrals TO service_role;
REVOKE UPDATE ON public.referrals FROM authenticated, anon;
GRANT SELECT ON public.transcriptions TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.transcriptions TO authenticated;
GRANT ALL ON public.transcriptions TO service_role;
GRANT SELECT ON public.podcast_tags TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.podcast_tags TO authenticated;
GRANT ALL ON public.podcast_tags TO service_role;
GRANT SELECT ON public.episode_tags TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.episode_tags TO authenticated;
GRANT ALL ON public.episode_tags TO service_role;
GRANT SELECT ON public.bible_scripture_cache TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.bible_scripture_cache TO authenticated;
GRANT ALL ON public.bible_scripture_cache TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.iap_receipts TO authenticated;
GRANT ALL ON public.iap_receipts TO service_role;

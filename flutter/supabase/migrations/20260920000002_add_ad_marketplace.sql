-- Ad Marketplace: dynamic ad insertion

-- ── 1. Ads ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.ads (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  advertiser_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  title text NOT NULL,
  body text,
  audio_url text NOT NULL,
  image_url text,
  target_url text,
  duration_seconds integer NOT NULL,
  impression_limit integer,
  impressions_count integer NOT NULL DEFAULT 0,
  clicks_count integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paused', 'completed', 'rejected')),
  category text,
  regions text[] DEFAULT '{}',
  start_date timestamptz NOT NULL DEFAULT now(),
  end_date timestamptz,
  budget_coins integer NOT NULL DEFAULT 0,
  spent_coins integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ── 2. Ad placements (which episodes/podcasts an ad runs on) ─────────
CREATE TABLE IF NOT EXISTS public.ad_placements (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  ad_id uuid NOT NULL REFERENCES public.ads (id) ON DELETE CASCADE,
  episode_id uuid REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  podcast_id uuid REFERENCES public.podcasts ("Id") ON DELETE CASCADE,
  position text NOT NULL DEFAULT 'pre-roll' CHECK (position IN ('pre-roll', 'mid-roll', 'post-roll')),
  inserted_at timestamptz NOT NULL DEFAULT now()
);

-- ── 3. Ad impressions / clicks / completions ──────────────────────────
CREATE TABLE IF NOT EXISTS public.ad_impressions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  ad_id uuid NOT NULL REFERENCES public.ads (id) ON DELETE CASCADE,
  user_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  episode_id uuid REFERENCES public.episodes ("Id") ON DELETE SET NULL,
  impression_type text NOT NULL DEFAULT 'impression' CHECK (impression_type IN ('impression', 'click', 'complete')),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ── 4. Row-Level Security ─────────────────────────────────────────────
ALTER TABLE public.ads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ad_placements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ad_impressions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Advertisers manage own ads" ON public.ads;
CREATE POLICY "Advertisers manage own ads"
  ON public.ads FOR ALL
  USING (auth.uid() = advertiser_id)
  WITH CHECK (auth.uid() = advertiser_id);

DROP POLICY IF EXISTS "Public can view active ads" ON public.ads;
CREATE POLICY "Public can view active ads"
  ON public.ads FOR SELECT
  USING (status = 'active');

DROP POLICY IF EXISTS "Ad placements public read" ON public.ad_placements;
CREATE POLICY "Ad placements public read"
  ON public.ad_placements FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Ad impressions insert" ON public.ad_impressions;
CREATE POLICY "Ad impressions insert"
  ON public.ad_impressions FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Advertisers view own impressions" ON public.ad_impressions;
CREATE POLICY "Advertisers view own impressions"
  ON public.ad_impressions FOR SELECT
  USING (
    ad_id IN (SELECT id FROM public.ads WHERE advertiser_id = auth.uid())
  );

-- ── 5. Indexes ────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_ads_advertiser_id ON public.ads (advertiser_id);
CREATE INDEX IF NOT EXISTS idx_ads_status ON public.ads (status);
CREATE INDEX IF NOT EXISTS idx_ad_placements_episode_id ON public.ad_placements (episode_id);
CREATE INDEX IF NOT EXISTS idx_ad_placements_podcast_id ON public.ad_placements (podcast_id);
CREATE INDEX IF NOT EXISTS idx_ad_impressions_ad_id ON public.ad_impressions (ad_id);

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT ON public.ads TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.ads TO authenticated;
GRANT ALL ON public.ads TO service_role;
GRANT SELECT ON public.ad_placements TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.ad_placements TO authenticated;
GRANT ALL ON public.ad_placements TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.ad_impressions TO authenticated;
GRANT ALL ON public.ad_impressions TO service_role;

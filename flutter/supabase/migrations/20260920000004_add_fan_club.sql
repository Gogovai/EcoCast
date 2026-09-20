-- Fan Club: creator membership tiers
CREATE TABLE IF NOT EXISTS public.fan_club_tiers (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  creator_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  price_coins_monthly integer NOT NULL,
  price_coins_yearly integer,
  perks jsonb DEFAULT '[]'::jsonb,
  badge_color text DEFAULT '#F5A623',
  is_active boolean NOT NULL DEFAULT true,
  member_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.fan_club_members (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  tier_id uuid NOT NULL REFERENCES public.fan_club_tiers (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'cancelled')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz,
  cancelled_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, tier_id)
);

CREATE TABLE IF NOT EXISTS public.fan_club_posts (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  creator_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  required_tier_id uuid REFERENCES public.fan_club_tiers (id) ON DELETE SET NULL,
  title text NOT NULL,
  body text,
  attachment_url text,
  is_pinned boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- RLS
ALTER TABLE public.fan_club_tiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fan_club_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fan_club_posts ENABLE ROW LEVEL SECURITY;

-- Tiers: public read active, creator manage own
DROP POLICY IF EXISTS "Public view active tiers" ON public.fan_club_tiers;
CREATE POLICY "Public view active tiers" ON public.fan_club_tiers FOR SELECT USING (is_active = true);
DROP POLICY IF EXISTS "Creators manage own tiers" ON public.fan_club_tiers;
CREATE POLICY "Creators manage own tiers" ON public.fan_club_tiers FOR ALL USING (auth.uid() = creator_id);

-- Members: patrons manage own, creators view their members
DROP POLICY IF EXISTS "Members manage own" ON public.fan_club_members;
CREATE POLICY "Members manage own" ON public.fan_club_members FOR ALL USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Creators view members" ON public.fan_club_members;
CREATE POLICY "Creators view members" ON public.fan_club_members FOR SELECT USING (
  tier_id IN (SELECT id FROM public.fan_club_tiers WHERE creator_id = auth.uid())
);

-- Posts: creators manage, members read if they have access
DROP POLICY IF EXISTS "Creators manage posts" ON public.fan_club_posts;
CREATE POLICY "Creators manage posts" ON public.fan_club_posts FOR ALL USING (auth.uid() = creator_id);
DROP POLICY IF EXISTS "Members view posts" ON public.fan_club_posts;
CREATE POLICY "Members view posts" ON public.fan_club_posts FOR SELECT USING (
  required_tier_id IS NULL OR
  required_tier_id IN (
    SELECT fm.tier_id FROM public.fan_club_members fm
    WHERE fm.user_id = auth.uid() AND fm.status = 'active'
  )
);

CREATE INDEX IF NOT EXISTS idx_fan_club_tiers_creator_id ON public.fan_club_tiers (creator_id);
CREATE INDEX IF NOT EXISTS idx_fan_club_members_user_id ON public.fan_club_members (user_id);
CREATE INDEX IF NOT EXISTS idx_fan_club_members_tier_id ON public.fan_club_members (tier_id);
CREATE INDEX IF NOT EXISTS idx_fan_club_posts_creator_id ON public.fan_club_posts (creator_id);

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT ON public.fan_club_tiers TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fan_club_tiers TO authenticated;
GRANT ALL ON public.fan_club_tiers TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fan_club_members TO authenticated;
GRANT ALL ON public.fan_club_members TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.fan_club_posts TO authenticated;
GRANT ALL ON public.fan_club_posts TO service_role;

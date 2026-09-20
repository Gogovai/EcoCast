-- Patron Program: recurring fan funding (Podbean parity)
-- Creators define tiers; listeners subscribe for recurring coin funding.

-- ── 1. Tiers ────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.patron_tiers (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  creator_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  amount_coins integer NOT NULL,
  interval_months integer NOT NULL DEFAULT 1,
  perks jsonb DEFAULT '[]'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  patron_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.patron_tiers IS
  'Creator-defined recurring patron tiers for fan funding.';

-- ── 2. Subscriptions ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.patron_subscriptions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  patron_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  tier_id uuid NOT NULL REFERENCES public.patron_tiers (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paused', 'cancelled')),
  started_at timestamptz NOT NULL DEFAULT now(),
  next_billing_at timestamptz NOT NULL,
  cancelled_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (patron_id, tier_id)
);

COMMENT ON TABLE public.patron_subscriptions IS
  'Listener subscriptions to creator patron tiers.';

-- ── 3. Transactions ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.patron_transactions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  subscription_id uuid NOT NULL REFERENCES public.patron_subscriptions (id) ON DELETE CASCADE,
  amount_coins integer NOT NULL,
  status text NOT NULL DEFAULT 'completed',
  created_at timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.patron_transactions IS
  'Coin ledger for patron subscription charges.';

-- ── 4. Row-Level Security ───────────────────────────────────────────────
ALTER TABLE public.patron_tiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.patron_subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.patron_transactions ENABLE ROW LEVEL SECURITY;

-- Tiers: public read for active tiers, full manage for creators
DROP POLICY IF EXISTS "Public can view active tiers" ON public.patron_tiers;
CREATE POLICY "Public can view active tiers"
  ON public.patron_tiers FOR SELECT
  USING (is_active = true);

DROP POLICY IF EXISTS "Creators manage own tiers" ON public.patron_tiers;
CREATE POLICY "Creators manage own tiers"
  ON public.patron_tiers FOR ALL
  USING (auth.uid() = creator_id)
  WITH CHECK (auth.uid() = creator_id);

-- Subscriptions: patrons manage their own, creators can view their patrons
DROP POLICY IF EXISTS "Patrons manage own subscriptions" ON public.patron_subscriptions;
CREATE POLICY "Patrons manage own subscriptions"
  ON public.patron_subscriptions FOR ALL
  USING (auth.uid() = patron_id)
  WITH CHECK (auth.uid() = patron_id);

DROP POLICY IF EXISTS "Creators view patron subscriptions" ON public.patron_subscriptions;
CREATE POLICY "Creators view patron subscriptions"
  ON public.patron_subscriptions FOR SELECT
  USING (
    tier_id IN (
      SELECT id FROM public.patron_tiers WHERE creator_id = auth.uid()
    )
  );

-- Transactions: patrons view own, creators view their patrons'
DROP POLICY IF EXISTS "Patrons view own transactions" ON public.patron_transactions;
CREATE POLICY "Patrons view own transactions"
  ON public.patron_transactions FOR SELECT
  USING (
    subscription_id IN (
      SELECT id FROM public.patron_subscriptions WHERE patron_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Creators view patron transactions" ON public.patron_transactions;
CREATE POLICY "Creators view patron transactions"
  ON public.patron_transactions FOR SELECT
  USING (
    subscription_id IN (
      SELECT ps.id FROM public.patron_subscriptions ps
      JOIN public.patron_tiers pt ON ps.tier_id = pt.id
      WHERE pt.creator_id = auth.uid()
    )
  );

-- ── 5. Indexes ──────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_patron_tiers_creator_id
  ON public.patron_tiers (creator_id);

CREATE INDEX IF NOT EXISTS idx_patron_subscriptions_patron_id
  ON public.patron_subscriptions (patron_id);

CREATE INDEX IF NOT EXISTS idx_patron_subscriptions_tier_id
  ON public.patron_subscriptions (tier_id);

CREATE INDEX IF NOT EXISTS idx_patron_transactions_subscription_id
  ON public.patron_transactions (subscription_id);

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT ON public.patron_tiers TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.patron_tiers TO authenticated;
GRANT ALL ON public.patron_tiers TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.patron_subscriptions TO authenticated;
GRANT ALL ON public.patron_subscriptions TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.patron_transactions TO authenticated;
GRANT ALL ON public.patron_transactions TO service_role;

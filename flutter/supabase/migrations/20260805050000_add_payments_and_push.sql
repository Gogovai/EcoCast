-- ============================================================================
-- EcoCast · Payments + Push Notifications
-- ----------------------------------------------------------------------------
-- Backs the Stripe integration and the push-notification pipeline:
--
--   • `subscriptions`   — premium plans (granted by the stripe webhook).
--   • `push_tokens`     — per-device FCM/APNs tokens registered by the app.
--   • `record_stripe_coin_purchase` — webhook-only RPC that credits coins for
--     an explicit user id, idempotent per Stripe session.
--   • `grant_premium`   — webhook-only RPC that activates Premium Verified.
--
-- The RPCs are SECURITY DEFINER and only executable by `service_role`, so a
-- signed-in user can never credit their own wallet or self-grant premium.
-- ============================================================================

-- ── 1. Premium subscriptions ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.subscriptions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  plan text NOT NULL CHECK (plan IN ('premium_verified', 'premium_verified_yearly')),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'canceled', 'past_due')),
  stripe_session text UNIQUE,
  current_period_end timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_subscriptions_user ON public.subscriptions (user_id);

-- Premium timestamps on the creator profile (verified badge + expiry).
ALTER TABLE public.creator_profiles
  ADD COLUMN IF NOT EXISTS premium_verified boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS premium_until timestamptz;

-- ── 2. Push tokens (FCM / APNs) ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.push_tokens (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  token text NOT NULL,
  platform text NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios', 'web')),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, token)
);
CREATE INDEX IF NOT EXISTS idx_push_tokens_user ON public.push_tokens (user_id);

-- ── 3. updated_at trigger coverage ───────────────────────────────────────
DROP TRIGGER IF EXISTS set_subscriptions_updated_at ON public.subscriptions;
CREATE TRIGGER set_subscriptions_updated_at BEFORE UPDATE ON public.subscriptions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS set_push_tokens_updated_at ON public.push_tokens;
CREATE TRIGGER set_push_tokens_updated_at BEFORE UPDATE ON public.push_tokens
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ── 4. Webhook-only RPCs ─────────────────────────────────────────────────
-- Credit coins for an explicit user after a successful Stripe payment.
-- Idempotent: a session id can only credit once.
CREATE OR REPLACE FUNCTION public.record_stripe_coin_purchase(
  p_user_id uuid,
  p_coin_amount integer,
  p_stripe_session text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_coins_id uuid;
BEGIN
  IF p_user_id IS NULL THEN RAISE EXCEPTION 'Missing user'; END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;
  IF p_stripe_session IS NULL OR p_stripe_session = '' THEN
    RAISE EXCEPTION 'Missing stripe session';
  END IF;

  -- Idempotency guard: the session id is recorded on the coin top-up.
  IF EXISTS (
    SELECT 1 FROM public.wallet_transactions
    WHERE "Description" = 'stripe:' || p_stripe_session
  ) THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  -- Ensure the coins + wallet rows exist for this user.
  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased",
                            "TotalSpent", "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_user_id, 0, 0, 0, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;
  INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                      "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                      "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_user_id, 0, 0, 0, 0, 0, 0, 0, now(), now())
  ON CONFLICT ("CreatorId") DO NOTHING;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = p_user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + p_coin_amount,
      "TotalPurchased" = "TotalPurchased" + p_coin_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = p_user_id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, p_user_id, 'topUp', p_coin_amount,
          'stripe:' || p_stripe_session, 'completed', now(), now());

  RETURN jsonb_build_object('ok', true, 'coins', p_coin_amount);
END;
$$;

-- Activate Premium Verified for an explicit user after checkout completes.
CREATE OR REPLACE FUNCTION public.grant_premium(
  p_user_id uuid,
  p_plan text,
  p_stripe_session text,
  p_period_end timestamptz DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inserted boolean;
BEGIN
  IF p_user_id IS NULL THEN RAISE EXCEPTION 'Missing user'; END IF;
  IF p_plan NOT IN ('premium_verified', 'premium_verified_yearly') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_plan');
  END IF;

  INSERT INTO public.subscriptions (user_id, plan, stripe_session, current_period_end)
  VALUES (p_user_id, p_plan, p_stripe_session, p_period_end)
  ON CONFLICT (stripe_session) DO NOTHING
  RETURNING true INTO v_inserted;

  IF v_inserted IS NULL THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  -- Unlock Premium Verified on the creator profile (creator_profiles is
  -- created on creator activation; upsert so premium works for listeners too).
  INSERT INTO public.creator_profiles (user_id, premium_verified, premium_until, is_verified)
  VALUES (p_user_id, true, p_period_end, true)
  ON CONFLICT (user_id) DO UPDATE SET
    premium_verified = true,
    premium_until = GREATEST(
      COALESCE(public.creator_profiles.premium_until, now()),
      COALESCE(p_period_end, now())
    ),
    is_verified = true,
    updated_at = now();

  RETURN jsonb_build_object('ok', true, 'plan', p_plan);
END;
$$;

-- ── 5. RLS ───────────────────────────────────────────────────────────────
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.push_tokens ENABLE ROW LEVEL SECURITY;

-- subscriptions: owner can read their own; writes are webhook-only
-- (service_role bypasses RLS, and no INSERT/UPDATE policies exist).
DROP POLICY IF EXISTS "subscriptions_select_own" ON public.subscriptions;
CREATE POLICY "subscriptions_select_own" ON public.subscriptions
  FOR SELECT TO authenticated USING (user_id = auth.uid());

-- push_tokens: owner manages their own devices.
DROP POLICY IF EXISTS "push_tokens_select_own" ON public.push_tokens;
CREATE POLICY "push_tokens_select_own" ON public.push_tokens
  FOR SELECT TO authenticated USING (user_id = auth.uid());
DROP POLICY IF EXISTS "push_tokens_insert_own" ON public.push_tokens;
CREATE POLICY "push_tokens_insert_own" ON public.push_tokens
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "push_tokens_update_own" ON public.push_tokens;
CREATE POLICY "push_tokens_update_own" ON public.push_tokens
  FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "push_tokens_delete_own" ON public.push_tokens;
CREATE POLICY "push_tokens_delete_own" ON public.push_tokens
  FOR DELETE TO authenticated USING (user_id = auth.uid());

-- ── 6. Grants ────────────────────────────────────────────────────────────
-- Webhook-only RPCs: service_role only (never callable by app users).
REVOKE ALL ON FUNCTION public.record_stripe_coin_purchase(uuid, integer, text) FROM public;
REVOKE ALL ON FUNCTION public.grant_premium(uuid, text, text, timestamptz) FROM public;
GRANT EXECUTE ON FUNCTION public.record_stripe_coin_purchase(uuid, integer, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.grant_premium(uuid, text, text, timestamptz) TO service_role;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.push_tokens TO authenticated;
GRANT SELECT ON public.subscriptions TO authenticated;
GRANT ALL ON public.subscriptions TO service_role;
GRANT ALL ON public.push_tokens TO service_role;

-- ── 7. Realtime ──────────────────────────────────────────────────────────
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['subscriptions'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

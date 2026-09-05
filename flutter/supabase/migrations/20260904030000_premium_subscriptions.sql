-- ============================================================================
-- EcoCast · Premium Subscriptions (Phase 3)
-- ----------------------------------------------------------------------------
-- Closes the audit finding "Stripe premium has no cancel/revoke webhook":
-- the old flow only recorded `checkout.session.completed` and premium never
-- renewed or expired. This adds:
--
--   1. Stripe subscription/customer ids + full status set on `subscriptions`,
--      a unique per-user subscription (renewals upsert instead of adding rows).
--   2. `sync_subscription` / `revoke_premium_by_subscription` — service-role
--      RPCs for `customer.subscription.updated|deleted` webhooks.
--   3. `has_active_premium()` — the RLS authority for premium content.
--   4. `episodes.IsPremium` + RLS: premium episodes are visible only to
--      subscribers (and the owner/admin); the public RSS feed excludes them.
-- ============================================================================

-- ── 1. subscriptions: stripe ids + full status set ──────────────────────
ALTER TABLE public.subscriptions
  ADD COLUMN IF NOT EXISTS stripe_customer_id text,
  ADD COLUMN IF NOT EXISTS stripe_subscription_id text;

-- Full Stripe subscription status set: renewals/status webhooks forward the
-- raw Stripe status, and `sync_subscription` must never hit a CHECK failure
-- (a 500 would make Stripe retry the webhook forever).
ALTER TABLE public.subscriptions DROP CONSTRAINT IF EXISTS subscriptions_status_check;
ALTER TABLE public.subscriptions ADD CONSTRAINT subscriptions_status_check
  CHECK (status IN ('active', 'trialing', 'past_due', 'unpaid', 'canceled',
                    'incomplete', 'incomplete_expired', 'paused'));

-- One subscription per user (renewals update the row). Dedupe any legacy
-- rows first so the unique index can be created on existing databases.
DELETE FROM public.subscriptions a
USING public.subscriptions b
WHERE a.user_id = b.user_id AND a.created_at < b.created_at;

CREATE UNIQUE INDEX IF NOT EXISTS subscriptions_user_uniq
  ON public.subscriptions (user_id);
CREATE UNIQUE INDEX IF NOT EXISTS subscriptions_stripe_sub_uniq
  ON public.subscriptions (stripe_subscription_id)
  WHERE stripe_subscription_id IS NOT NULL;

-- ── 2. grant_premium: upsert by user (renewals refresh the period) ───────
-- Drop the legacy 4-arg overload (20260805050000) — the webhook now passes
-- stripe ids + status to the 7-arg version below; the old one only recorded
-- `checkout.session.completed` and could never renew or expire access.
DROP FUNCTION IF EXISTS public.grant_premium(uuid, text, text, timestamptz);

CREATE OR REPLACE FUNCTION public.grant_premium(
  p_user_id uuid,
  p_plan text,
  p_stripe_session text,
  p_period_end timestamptz DEFAULT NULL,
  p_stripe_subscription text DEFAULT NULL,
  p_stripe_customer text DEFAULT NULL,
  p_status text DEFAULT 'active'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_user_id IS NULL THEN RAISE EXCEPTION 'Missing user'; END IF;
  IF p_plan NOT IN ('premium_verified', 'premium_verified_yearly') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_plan');
  END IF;
  IF p_status NOT IN ('active', 'trialing', 'past_due', 'unpaid', 'canceled',
                      'incomplete', 'incomplete_expired', 'paused') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_status');
  END IF;

  INSERT INTO public.subscriptions
    (user_id, plan, stripe_session, stripe_subscription_id, stripe_customer_id,
     status, current_period_end)
  VALUES
    (p_user_id, p_plan, p_stripe_session, p_stripe_subscription, p_stripe_customer,
     p_status, p_period_end)
  ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan,
    stripe_session = COALESCE(EXCLUDED.stripe_session, subscriptions.stripe_session),
    stripe_subscription_id = COALESCE(EXCLUDED.stripe_subscription_id, subscriptions.stripe_subscription_id),
    stripe_customer_id = COALESCE(EXCLUDED.stripe_customer_id, subscriptions.stripe_customer_id),
    status = EXCLUDED.status,
    current_period_end = EXCLUDED.current_period_end,
    updated_at = now();

  -- Unlock Premium Verified on the creator profile (preserves the original
  -- behavior; works for listeners too via the upsert).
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

-- ── 3. sync_subscription: renewal / status-change webhooks ───────────────
CREATE OR REPLACE FUNCTION public.sync_subscription(
  p_user_id uuid,
  p_plan text,
  p_status text,
  p_current_period_end timestamptz,
  p_stripe_subscription text,
  p_stripe_customer text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_user_id IS NULL THEN RAISE EXCEPTION 'Missing user'; END IF;
  IF p_plan NOT IN ('premium_verified', 'premium_verified_yearly') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_plan');
  END IF;
  IF p_status NOT IN ('active', 'trialing', 'past_due', 'unpaid', 'canceled',
                      'incomplete', 'incomplete_expired', 'paused') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_status');
  END IF;

  INSERT INTO public.subscriptions
    (user_id, plan, stripe_subscription_id, stripe_customer_id, status, current_period_end)
  VALUES
    (p_user_id, p_plan, p_stripe_subscription, p_stripe_customer, p_status, p_current_period_end)
  ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan,
    stripe_subscription_id = COALESCE(EXCLUDED.stripe_subscription_id, subscriptions.stripe_subscription_id),
    stripe_customer_id = COALESCE(EXCLUDED.stripe_customer_id, subscriptions.stripe_customer_id),
    status = EXCLUDED.status,
    current_period_end = EXCLUDED.current_period_end,
    updated_at = now();

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 4. revoke_premium_by_subscription: cancel / delete webhooks ──────────
CREATE OR REPLACE FUNCTION public.revoke_premium_by_subscription(p_stripe_subscription text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user uuid;
BEGIN
  IF p_stripe_subscription IS NULL OR p_stripe_subscription = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_subscription');
  END IF;

  -- Access ends now (not at period end) — a deleted/canceled subscription
  -- must not keep premium content open.
  UPDATE public.subscriptions
  SET status = 'canceled',
      current_period_end = least(COALESCE(current_period_end, now()), now()),
      updated_at = now()
  WHERE stripe_subscription_id = p_stripe_subscription
  RETURNING user_id INTO v_user;

  IF v_user IS NOT NULL THEN
    UPDATE public.creator_profiles
    SET premium_verified = false,
        premium_until = now(),
        updated_at = now()
    WHERE user_id = v_user;
  END IF;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 5. has_active_premium: the RLS authority ─────────────────────────────
CREATE OR REPLACE FUNCTION public.has_active_premium()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.subscriptions
    WHERE user_id = auth.uid()
      AND status IN ('active', 'trialing')
      AND (current_period_end IS NULL OR current_period_end > now())
  );
$$;

-- ── 6. Premium episodes ──────────────────────────────────────────────────
ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "IsPremium" boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_episodes_premium
  ON public.episodes ("IsPremium")
  WHERE "IsPremium" = true;

-- ── 7. RLS: premium episodes are subscriber-only ─────────────────────────
-- Public: published + NOT premium → everyone (anon included).
-- Premium: published + premium → only active subscribers.
-- Owner: the podcast creator sees everything (drafts, scheduled, premium).
DROP POLICY IF EXISTS "episodes_select_public" ON public.episodes;
CREATE POLICY "episodes_select_public" ON public.episodes
  FOR SELECT TO anon, authenticated
  USING (
    "IsPremium" = false
    AND EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."Status" = 'published'
    )
  );

DROP POLICY IF EXISTS "episodes_select_premium" ON public.episodes;
CREATE POLICY "episodes_select_premium" ON public.episodes
  FOR SELECT TO authenticated
  USING (
    "IsPremium" = true
    AND EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."Status" = 'published'
    )
    AND public.has_active_premium()
  );

DROP POLICY IF EXISTS "episodes_select_owner" ON public.episodes;
CREATE POLICY "episodes_select_owner" ON public.episodes
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = auth.uid()
    )
  );

-- ── 8. Grants ────────────────────────────────────────────────────────────
REVOKE ALL ON FUNCTION public.grant_premium(uuid, text, text, timestamptz, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.grant_premium(uuid, text, text, timestamptz, text, text, text) TO service_role;

REVOKE ALL ON FUNCTION public.sync_subscription(uuid, text, text, timestamptz, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.sync_subscription(uuid, text, text, timestamptz, text, text) TO service_role;

REVOKE ALL ON FUNCTION public.revoke_premium_by_subscription(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_premium_by_subscription(text) TO service_role;

REVOKE ALL ON FUNCTION public.has_active_premium() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_active_premium() TO authenticated, service_role;
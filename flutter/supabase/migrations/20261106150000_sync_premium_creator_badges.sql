-- Production-applied 2026-11-06. Keep creator premium badges in sync with
-- paid subscription status and non-null future expiration; do not treat
-- incomplete, past_due, canceled or expired subscriptions as verified.
CREATE OR REPLACE FUNCTION public.grant_premium(p_user_id uuid, p_plan text, p_stripe_session text, p_period_end timestamp with time zone DEFAULT NULL::timestamp with time zone, p_stripe_subscription text DEFAULT NULL::text, p_stripe_customer text DEFAULT NULL::text, p_status text DEFAULT 'active'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  VALUES (p_user_id, (p_status IN ('active','trialing') AND p_period_end IS NOT NULL AND p_period_end > now()), p_period_end, (p_status IN ('active','trialing') AND p_period_end IS NOT NULL AND p_period_end > now()))
  ON CONFLICT (user_id) DO UPDATE SET
    premium_verified = EXCLUDED.premium_verified,
    premium_until = EXCLUDED.premium_until,
    is_verified = creator_profiles.is_verified OR EXCLUDED.is_verified,
    updated_at = now();

  RETURN jsonb_build_object('ok', true, 'plan', p_plan);
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_subscription(p_user_id uuid, p_plan text, p_status text, p_current_period_end timestamp with time zone, p_stripe_subscription text, p_stripe_customer text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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

  INSERT INTO public.creator_profiles (user_id, premium_verified, premium_until, is_verified)
  VALUES (p_user_id,
    (p_status IN ('active','trialing') AND p_current_period_end IS NOT NULL AND p_current_period_end > now()),
    p_current_period_end,
    (p_status IN ('active','trialing') AND p_current_period_end IS NOT NULL AND p_current_period_end > now()))
  ON CONFLICT (user_id) DO UPDATE SET
    premium_verified = EXCLUDED.premium_verified,
    premium_until = EXCLUDED.premium_until,
    is_verified = creator_profiles.is_verified OR EXCLUDED.is_verified,
    updated_at = now();

  RETURN jsonb_build_object('ok', true);
END;
$function$;

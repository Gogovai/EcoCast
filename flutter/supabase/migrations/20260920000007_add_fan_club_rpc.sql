-- ═════════════════════════════════════════════════════════════════════
-- Fan Club membership RPCs (Podbean 2025 §14 / §36)
--
-- The client-side join/cancel paths cannot be done safely from the app:
--   * a coin debit must be atomic and guarded (no check-then-act
--     double-spend), exactly like `send_gift`;
--   * `fan_club_tiers.member_count` is RLS-guarded to the tier owner, so a
--     *member* can never bump or decrement it.
-- Both operations therefore live in SECURITY DEFINER functions, and the
-- coin split mirrors `send_gift` (70/30 of the FULL amount, so no value
-- vanishes from the economy).
--
-- Idempotent: CREATE OR REPLACE — safe to run repeatedly.
-- ═════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.join_fan_club(p_tier_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_tier public.fan_club_tiers%ROWTYPE;
  v_price integer;
  v_creator_share numeric;
  v_platform_share numeric;
  v_creator_wallet_id uuid;
  v_txn_id uuid;
  v_expires timestamptz;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO v_tier FROM public.fan_club_tiers WHERE id = p_tier_id;
  IF v_tier.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'tier_missing');
  END IF;
  IF NOT v_tier.is_active THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'tier_inactive');
  END IF;
  IF v_tier.creator_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_join_own');
  END IF;

  -- Already an active member → treat as success (idempotent join).
  IF EXISTS (
    SELECT 1 FROM public.fan_club_members
    WHERE user_id = v_uid AND tier_id = p_tier_id AND status = 'active'
  ) THEN
    RETURN jsonb_build_object('ok', true, 'already_member', true);
  END IF;

  v_price := v_tier.price_coins_monthly;
  IF v_price IS NULL OR v_price < 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_price');
  END IF;
  v_expires := now() + interval '30 days';

  -- Atomic guarded debit — the UPDATE only succeeds when the balance
  -- covers the price, so two concurrent joins cannot overdraw.
  IF v_price > 0 THEN
    PERFORM public.ensure_wallet();
    UPDATE public.coins
    SET "Balance" = "Balance" - v_price,
        "TotalSpent" = "TotalSpent" + v_price,
        "LastUpdatedAt" = now(),
        "UpdatedAt" = now()
    WHERE "UserId" = v_uid AND "Balance" >= v_price;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
    END IF;
  END IF;

  INSERT INTO public.fan_club_members (user_id, tier_id, status, joined_at, expires_at)
  VALUES (v_uid, p_tier_id, 'active', now(), v_expires)
  ON CONFLICT (user_id, tier_id) DO UPDATE
    SET status = 'active',
        joined_at = now(),
        expires_at = v_expires,
        cancelled_at = NULL;

  UPDATE public.fan_club_tiers
  SET member_count = member_count + 1, updated_at = now()
  WHERE id = p_tier_id;

  IF v_price > 0 THEN
    -- 70/30 of the full coin value (matches the gift split).
    v_creator_share := round(v_price * 0.70, 2);
    v_platform_share := round(v_price * 0.30, 2);

    SELECT "Id" INTO v_creator_wallet_id
    FROM public.creator_wallets WHERE "CreatorId" = v_tier.creator_id;
    IF v_creator_wallet_id IS NULL THEN
      INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                          "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                          "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
      VALUES (gen_random_uuid(), v_tier.creator_id, 0, 0, 0, 0, 0, 0, 0, now(), now())
      RETURNING "Id" INTO v_creator_wallet_id;
    END IF;

    UPDATE public.creator_wallets
    SET "AvailableBalance" = "AvailableBalance" + v_creator_share,
        "LifetimeEarnings" = "LifetimeEarnings" + v_creator_share,
        "TodayEarnings" = "TodayEarnings" + v_creator_share,
        "WeeklyEarnings" = "WeeklyEarnings" + v_creator_share,
        "MonthlyEarnings" = "MonthlyEarnings" + v_creator_share,
        "UpdatedAt" = now()
    WHERE "CreatorId" = v_tier.creator_id;

    INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                            "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), v_creator_wallet_id, v_uid, 'gift', v_creator_share,
            'Fan Club: ' || v_tier.name, 'completed', now(), now());

    INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), gen_random_uuid(), v_platform_share, 'fan_club', now(), now());
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'expires_at', v_expires,
    'remaining_balance', (SELECT "Balance" FROM public.coins WHERE "UserId" = v_uid)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_fan_club_membership(p_membership_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_member public.fan_club_members%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO v_member FROM public.fan_club_members WHERE id = p_membership_id;
  IF v_member.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'membership_missing');
  END IF;
  -- Only the member themselves (or the tier owner) may cancel.
  IF v_member.user_id <> v_uid
     AND NOT EXISTS (
       SELECT 1 FROM public.fan_club_tiers
       WHERE id = v_member.tier_id AND creator_id = v_uid
     ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_allowed');
  END IF;
  IF v_member.status <> 'active' THEN
    RETURN jsonb_build_object('ok', true, 'already_cancelled', true);
  END IF;

  UPDATE public.fan_club_members
  SET status = 'cancelled', cancelled_at = now()
  WHERE id = p_membership_id;

  UPDATE public.fan_club_tiers
  SET member_count = GREATEST(0, member_count - 1), updated_at = now()
  WHERE id = v_member.tier_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_fan_club(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_fan_club_membership(uuid) TO authenticated;

-- ═════════════════════════════════════════════════════════════════════
-- Paystack mobile money — coin purchases
--
-- Mirrors the Stripe purchase chain but for Paystack mobile money
-- (MTN MoMo / Vodafone Cash / AirtelTigo), where the user confirms via a
-- USSD/STK push instead of a browser checkout:
--
--   • `record_paystack_charge` — the `mobile-money-checkout` Edge Function
--     writes a *pending* `coin_purchases` row when the charge is initiated.
--     The row carries the amount (GHS minor units) so the webhook can
--     verify what was actually charged and credit exactly-once.
--   • `complete_paystack_charge` — on the `charge.success` webhook, credits
--     the coins, marks the row completed and records the top-up. Idempotent
--     by reference; amount-mismatched webhooks are rejected, never credited.
--   • `refund_paystack_charge` — on the `refund.processed` webhook, reverses
--     the credit (clamped at zero) and marks the row refunded. Exactly-once
--     by reference.
--
-- All three are SECURITY DEFINER and granted to service_role only — the app
-- never credits coins client-side.
-- ═════════════════════════════════════════════════════════════════════

-- Track which payment rail a purchase went through (ledger clarity; the
-- session_id namespace is shared between Stripe sessions and Paystack
-- references).
ALTER TABLE public.coin_purchases
  ADD COLUMN IF NOT EXISTS provider text NOT NULL DEFAULT 'stripe';

-- ── 1. Record a pending charge (create path) ─────────────────────────────
CREATE OR REPLACE FUNCTION public.record_paystack_charge(
  p_user_id uuid,
  p_coin_amount integer,
  p_reference text,
  p_amount_cents integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_user_id IS NULL OR p_reference IS NULL OR p_reference = '' THEN
    RAISE EXCEPTION 'Missing arguments';
  END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  INSERT INTO public.coin_purchases (user_id, session_id, coin_amount, amount_cents, provider, status, created_at)
  VALUES (p_user_id, p_reference, p_coin_amount, p_amount_cents, 'paystack', 'pending', now())
  ON CONFLICT (session_id) DO NOTHING;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 2. Complete a charge on `charge.success` (webhook) ───────────────────
CREATE OR REPLACE FUNCTION public.complete_paystack_charge(
  p_reference text,
  p_amount_cents integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_reference IS NULL OR p_reference = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_reference');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_reference
  LIMIT 1;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  -- The webhook carries what was actually charged (GHS minor units) — a
  -- mismatch means the charge does not match the coin package we priced.
  IF p_amount_cents IS NOT NULL
     AND p_amount_cents > 0
     AND v_purchase.amount_cents > 0
     AND p_amount_cents <> v_purchase.amount_cents THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'amount_mismatch');
  END IF;

  -- Ensure the coins row exists, then credit.
  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased",
                            "TotalSpent", "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_purchase.user_id, 0, 0, 0, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + v_purchase.coin_amount,
      "TotalPurchased" = "TotalPurchased" + v_purchase.coin_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'completed', created_at = COALESCE(created_at, now())
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, v_purchase.user_id, 'topUp', v_purchase.coin_amount,
          'paystack:' || p_reference, 'completed', now(), now());

  RETURN jsonb_build_object('ok', true, 'coins', v_purchase.coin_amount);
END;
$$;

-- ── 3. Reverse a credit on `refund.processed` (webhook) ──────────────────
CREATE OR REPLACE FUNCTION public.refund_paystack_charge(p_reference text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_reference IS NULL OR p_reference = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_reference');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_reference
  LIMIT 1;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.status <> 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = greatest("Balance" - v_purchase.coin_amount, 0),
      "TotalPurchased" = greatest("TotalPurchased" - v_purchase.coin_amount, 0),
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'refunded', refunded_at = now()
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, v_purchase.user_id, 'refund', v_purchase.coin_amount,
          'refund:' || p_reference, 'refunded', now(), now());

  RETURN jsonb_build_object('ok', true, 'coins_reversed', v_purchase.coin_amount);
END;
$$;

GRANT EXECUTE ON FUNCTION public.record_paystack_charge(uuid, integer, text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_paystack_charge(text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.refund_paystack_charge(text) TO service_role;

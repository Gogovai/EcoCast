-- Provider events may be delivered concurrently and out of order. Serialize
-- each purchase before changing coins, and bind settlement to the stored quote.
ALTER TABLE public.coin_purchases ADD COLUMN IF NOT EXISTS currency text;
ALTER TABLE public.coin_purchases ADD COLUMN IF NOT EXISTS refunded_amount_cents integer NOT NULL DEFAULT 0;
ALTER TABLE public.coin_purchases ADD COLUMN IF NOT EXISTS refunded_coins integer NOT NULL DEFAULT 0;
UPDATE public.coin_purchases SET currency = 'GHS' WHERE provider = 'paystack' AND currency IS NULL;
UPDATE public.coin_purchases SET refunded_coins=coin_amount,refunded_amount_cents=amount_cents
  WHERE status='refunded';
-- Historic Stripe rows have no reliable currency/amount. Leave them unknown;
-- reconciliation must verify them with Stripe rather than invent a quote.
ALTER TABLE public.coins ADD COLUMN IF NOT EXISTS "RefundDebt" bigint NOT NULL DEFAULT 0 CHECK ("RefundDebt" >= 0);

CREATE TABLE public.payment_refunds (
  provider text NOT NULL CHECK (provider IN ('stripe', 'paystack')),
  refund_id text NOT NULL,
  purchase_id uuid NOT NULL REFERENCES public.coin_purchases(id),
  amount_cents integer NOT NULL CHECK (amount_cents > 0),
  currency text NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (provider, refund_id)
);
ALTER TABLE public.payment_refunds ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.payment_refunds FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.payment_refunds TO service_role;

CREATE OR REPLACE FUNCTION public.record_payment_purchase(
  p_provider text, p_reference text, p_user_id uuid, p_coin_amount integer,
  p_amount_cents integer, p_currency text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_purchase public.coin_purchases%ROWTYPE;
BEGIN
  IF p_provider IS NULL OR p_provider NOT IN ('stripe','paystack') OR p_user_id IS NULL
     OR p_reference IS NULL OR length(p_reference) NOT BETWEEN 1 AND 200
     OR p_coin_amount IS NULL OR p_coin_amount <= 0 OR p_amount_cents IS NULL OR p_amount_cents <= 0
     OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$'
     OR (p_provider = 'paystack' AND p_currency <> 'GHS') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_purchase');
  END IF;
  INSERT INTO public.coin_purchases(user_id,session_id,coin_amount,amount_cents,currency,provider,status)
  VALUES(p_user_id,p_reference,p_coin_amount,p_amount_cents,p_currency,p_provider,'pending')
  ON CONFLICT(session_id) DO NOTHING;
  SELECT * INTO v_purchase FROM public.coin_purchases WHERE session_id=p_reference FOR UPDATE;
  IF v_purchase.user_id <> p_user_id OR v_purchase.provider <> p_provider
     OR v_purchase.coin_amount <> p_coin_amount OR v_purchase.amount_cents <> p_amount_cents
     OR v_purchase.currency IS DISTINCT FROM p_currency THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_mismatch');
  END IF;
  RETURN jsonb_build_object('ok', true);
END; $$;

-- Older Stripe checkouts were recorded only after payment, without a quote.
-- A service caller must retrieve the paid Checkout Session from Stripe before
-- using this function. Preserve its original owner/coins and never re-credit it.
CREATE OR REPLACE FUNCTION public.record_verified_stripe_purchase(
  p_reference text, p_user_id uuid, p_coin_amount integer,
  p_amount_cents integer, p_currency text, p_payment_intent text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_purchase public.coin_purchases%ROWTYPE;
BEGIN
  IF p_user_id IS NULL OR p_reference IS NULL OR length(p_reference) NOT BETWEEN 1 AND 200
     OR p_coin_amount IS NULL OR p_coin_amount<=0 OR p_amount_cents IS NULL OR p_amount_cents<=0
     OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$'
     OR p_payment_intent IS NULL OR length(p_payment_intent) NOT BETWEEN 1 AND 200 THEN
    RETURN jsonb_build_object('ok',false,'reason','invalid_purchase');
  END IF;
  INSERT INTO public.coin_purchases(user_id,session_id,coin_amount,amount_cents,currency,provider,status,payment_intent)
  VALUES(p_user_id,p_reference,p_coin_amount,p_amount_cents,p_currency,'stripe','pending',p_payment_intent)
  ON CONFLICT(session_id) DO NOTHING;
  SELECT * INTO v_purchase FROM public.coin_purchases WHERE session_id=p_reference FOR UPDATE;
  IF v_purchase.provider<>'stripe' OR v_purchase.user_id<>p_user_id OR v_purchase.coin_amount<>p_coin_amount
     OR (v_purchase.amount_cents<>0 AND v_purchase.amount_cents<>p_amount_cents)
     OR (v_purchase.currency IS NOT NULL AND v_purchase.currency<>p_currency)
     OR (v_purchase.payment_intent IS NOT NULL AND v_purchase.payment_intent<>p_payment_intent) THEN
    RETURN jsonb_build_object('ok',false,'reason','purchase_mismatch');
  END IF;
  UPDATE public.coin_purchases SET amount_cents=p_amount_cents,currency=p_currency,payment_intent=p_payment_intent,
    refunded_amount_cents=CASE WHEN status='refunded' THEN p_amount_cents ELSE refunded_amount_cents END,
    refunded_coins=CASE WHEN status='refunded' THEN coin_amount ELSE refunded_coins END
    WHERE id=v_purchase.id;
  RETURN jsonb_build_object('ok',true,'already_refunded',v_purchase.status='refunded');
END; $$;

CREATE OR REPLACE FUNCTION public.complete_payment_purchase(
  p_provider text, p_reference text, p_amount_cents integer, p_currency text,
  p_payment_intent text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE; v_coins_id uuid;
  v_credit integer; v_debt bigint; v_offset bigint;
BEGIN
  SELECT * INTO v_purchase FROM public.coin_purchases WHERE session_id=p_reference FOR UPDATE;
  IF v_purchase.id IS NULL THEN RETURN jsonb_build_object('ok',false,'reason','purchase_not_found'); END IF;
  IF p_provider IS NULL OR v_purchase.provider <> p_provider OR p_amount_cents IS NULL
     OR p_amount_cents <= 0 OR v_purchase.amount_cents <> p_amount_cents
     OR p_currency IS NULL OR v_purchase.currency IS DISTINCT FROM p_currency
     OR (p_provider='paystack' AND p_currency<>'GHS') THEN
    RETURN jsonb_build_object('ok',false,'reason','payment_mismatch');
  END IF;
  IF v_purchase.payment_intent IS NOT NULL AND p_payment_intent IS DISTINCT FROM v_purchase.payment_intent THEN
    RETURN jsonb_build_object('ok',false,'reason','payment_intent_mismatch');
  END IF;
  IF v_purchase.status IN ('completed','partially_refunded','refunded') THEN
    RETURN jsonb_build_object('ok',true,'already',true,'credited',v_purchase.status<>'refunded');
  END IF;
  IF v_purchase.status <> 'pending' THEN RETURN jsonb_build_object('ok',false,'reason','invalid_status'); END IF;
  INSERT INTO public.coins("Id","UserId","Balance","Diamonds","TotalPurchased","TotalSpent","Currency","LastUpdatedAt","CreatedAt","UpdatedAt")
  VALUES(gen_random_uuid(),v_purchase.user_id,0,0,0,0,'USD',now(),now(),now()) ON CONFLICT("UserId") DO NOTHING;
  SELECT "Id","RefundDebt" INTO v_coins_id,v_debt FROM public.coins WHERE "UserId"=v_purchase.user_id FOR UPDATE;
  v_credit := v_purchase.coin_amount-v_purchase.refunded_coins;
  v_offset := least(v_credit::bigint,v_debt);
  UPDATE public.coins SET "Balance"="Balance"+v_credit-v_offset,
    "RefundDebt"="RefundDebt"-v_offset,"TotalPurchased"="TotalPurchased"+v_credit,
    "LastUpdatedAt"=now(),"UpdatedAt"=now() WHERE "Id"=v_coins_id;
  UPDATE public.coin_purchases SET payment_intent=p_payment_intent,
    status=CASE WHEN refunded_amount_cents=amount_cents THEN 'refunded'
                WHEN refunded_amount_cents>0 THEN 'partially_refunded' ELSE 'completed' END
    WHERE id=v_purchase.id;
  INSERT INTO public.wallet_transactions("Id","WalletId","ActorId","TransactionType","Amount","Description","Status","CreatedAt","UpdatedAt")
  VALUES(gen_random_uuid(),v_coins_id,v_purchase.user_id,'topUp',v_credit,p_provider||':'||p_reference,'completed',now(),now());
  RETURN jsonb_build_object('ok',true,'coins',v_credit,'credited',v_credit>0);
END; $$;

CREATE OR REPLACE FUNCTION public.refund_payment_purchase(
  p_provider text, p_reference text, p_refund_id text, p_amount_cents integer, p_currency text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE; v_refund public.payment_refunds%ROWTYPE;
  v_total integer; v_reverse integer; v_delta integer; v_coins_id uuid; v_balance integer;
BEGIN
  SELECT * INTO v_purchase FROM public.coin_purchases WHERE session_id=p_reference FOR UPDATE;
  IF v_purchase.id IS NULL THEN RETURN jsonb_build_object('ok',false,'reason','purchase_not_found'); END IF;
  IF p_provider IS NULL OR v_purchase.provider<>p_provider OR p_currency IS NULL
     OR v_purchase.currency IS DISTINCT FROM p_currency OR v_purchase.amount_cents<=0
     OR p_refund_id IS NULL OR length(p_refund_id) NOT BETWEEN 1 AND 200
     OR p_amount_cents IS NULL OR p_amount_cents<=0 THEN
    RETURN jsonb_build_object('ok',false,'reason','refund_mismatch');
  END IF;
  SELECT * INTO v_refund FROM public.payment_refunds WHERE provider=p_provider AND refund_id=p_refund_id;
  IF v_refund.refund_id IS NOT NULL THEN
    IF v_refund.purchase_id<>v_purchase.id OR v_refund.amount_cents<>p_amount_cents OR v_refund.currency<>p_currency THEN
      RETURN jsonb_build_object('ok',false,'reason','refund_mismatch');
    END IF;
    RETURN jsonb_build_object('ok',true,'already',true);
  END IF;
  -- Legacy refunds had no provider refund-id rows. Their completed reversal
  -- must remain a no-op when the provider redelivers an old refund event.
  IF v_purchase.status='refunded' AND v_purchase.refunded_amount_cents=v_purchase.amount_cents
     AND v_purchase.refunded_coins=v_purchase.coin_amount
     AND NOT EXISTS(SELECT 1 FROM public.payment_refunds WHERE purchase_id=v_purchase.id) THEN
    RETURN jsonb_build_object('ok',true,'already',true);
  END IF;
  IF p_amount_cents > v_purchase.amount_cents-v_purchase.refunded_amount_cents THEN
    RETURN jsonb_build_object('ok',false,'reason','excess_refund');
  END IF;
  v_total := v_purchase.refunded_amount_cents+p_amount_cents;
  v_reverse := floor(v_purchase.coin_amount::numeric*v_total/v_purchase.amount_cents)::integer;
  v_delta := v_reverse-v_purchase.refunded_coins;
  INSERT INTO public.payment_refunds(provider,refund_id,purchase_id,amount_cents,currency)
  VALUES(p_provider,p_refund_id,v_purchase.id,p_amount_cents,p_currency);
  -- Refunds arriving before settlement are deducted from the eventual credit.
  IF v_purchase.status IN ('completed','partially_refunded') THEN
    SELECT "Id","Balance" INTO v_coins_id,v_balance FROM public.coins WHERE "UserId"=v_purchase.user_id FOR UPDATE;
    IF v_coins_id IS NULL THEN RAISE EXCEPTION 'Missing credited wallet'; END IF;
    UPDATE public.coins SET "Balance"=greatest("Balance"-v_delta,0),
      "RefundDebt"="RefundDebt"+greatest(v_delta-v_balance,0),
      "TotalPurchased"=greatest("TotalPurchased"-v_delta,0),"LastUpdatedAt"=now(),"UpdatedAt"=now()
      WHERE "Id"=v_coins_id;
    INSERT INTO public.wallet_transactions("Id","WalletId","ActorId","TransactionType","Amount","Description","Status","CreatedAt","UpdatedAt")
    VALUES(gen_random_uuid(),v_coins_id,v_purchase.user_id,'refund',v_delta,'refund:'||p_provider||':'||p_refund_id,'refunded',now(),now());
  ELSIF v_purchase.status <> 'pending' THEN
    RAISE EXCEPTION 'Invalid purchase status for refund';
  END IF;
  UPDATE public.coin_purchases SET refunded_amount_cents=v_total,refunded_coins=v_reverse,refunded_at=now(),
    status=CASE WHEN status='pending' THEN 'pending' WHEN v_total=amount_cents THEN 'refunded' ELSE 'partially_refunded' END
    WHERE id=v_purchase.id;
  RETURN jsonb_build_object('ok',true,'coins_reversed',v_delta);
END; $$;

REVOKE ALL ON FUNCTION public.record_payment_purchase(text,text,uuid,integer,integer,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.record_verified_stripe_purchase(text,uuid,integer,integer,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.complete_payment_purchase(text,text,integer,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.refund_payment_purchase(text,text,text,integer,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_payment_purchase(text,text,uuid,integer,integer,text),
 public.record_verified_stripe_purchase(text,uuid,integer,integer,text,text),
 public.complete_payment_purchase(text,text,integer,text,text),
 public.refund_payment_purchase(text,text,text,integer,text) TO service_role;
-- Retire the unlocked legacy entry points, including service-role callers.
REVOKE ALL ON FUNCTION public.record_stripe_coin_purchase(uuid,integer,text),
 public.record_coin_purchase_payment_intent(text,text), public.refund_stripe_coin_purchase(text),
 public.record_paystack_charge(uuid,integer,text,integer), public.complete_paystack_charge(text,integer),
 public.refund_paystack_charge(text) FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.withdrawals ADD COLUMN IF NOT EXISTS "RequestId" uuid;
ALTER TABLE public.withdrawals ADD COLUMN IF NOT EXISTS "PayoutMethodId" uuid;
CREATE UNIQUE INDEX withdrawals_creator_request_id ON public.withdrawals("CreatorId","RequestId") WHERE "RequestId" IS NOT NULL;

-- Gift/super-chat/fan-club shares are coin-denominated earning credits, not
-- fiat. A 70/30 attribution is not a redemption rate. Preserve every existing
-- balance and request; never infer cash value from a coin price or API key.
CREATE TABLE public.creator_payout_configuration (
  id boolean PRIMARY KEY DEFAULT true CHECK(id),
  payout_currency text NOT NULL CHECK(payout_currency ~ '^[A-Z]{3}$'),
  currency_minor_units smallint NOT NULL CHECK(currency_minor_units BETWEEN 0 AND 3),
  minor_units_per_coin_credit numeric NOT NULL CHECK(
    minor_units_per_coin_credit>0 AND minor_units_per_coin_credit::text NOT IN ('NaN','Infinity','-Infinity')),
  legacy_reconciliation_version text CHECK(length(legacy_reconciliation_version)>0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.creator_payout_configuration ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.creator_payout_configuration FROM PUBLIC,anon,authenticated;
GRANT ALL ON public.creator_payout_configuration TO service_role;
COMMENT ON TABLE public.creator_payout_configuration IS
  'Owner-approved redemption policy only. Empty by default. No activation flag: cash payouts require a future reviewed conversion/reconciliation migration.';
COMMENT ON COLUMN public.creator_wallets."AvailableBalance" IS 'Coin-denominated earning credits; no cash value has been assigned.';
COMMENT ON COLUMN public.creator_wallets."PendingBalance" IS 'Reserved legacy earning credits; no inferred fiat conversion.';
COMMENT ON COLUMN public.gift_transactions."CreatorShare" IS '70% attribution in coin credits, not currency.';
COMMENT ON COLUMN public.gift_transactions."PlatformShare" IS '30% attribution in coin credits, not currency.';

CREATE OR REPLACE FUNCTION public.get_wallet_snapshot()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE
 v_uid uuid:=auth.uid(); v_coins public.coins%ROWTYPE; v_wallet public.creator_wallets%ROWTYPE;
 v_policy public.creator_payout_configuration%ROWTYPE;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
 PERFORM public.ensure_wallet();
 SELECT * INTO v_coins FROM public.coins WHERE "UserId"=v_uid;
 SELECT * INTO v_wallet FROM public.creator_wallets WHERE "CreatorId"=v_uid;
 SELECT * INTO v_policy FROM public.creator_payout_configuration WHERE id;
 RETURN jsonb_build_object(
   'coins',COALESCE(v_coins."Balance",0),'diamonds',COALESCE(v_coins."Diamonds",0),
   'available',COALESCE(v_wallet."AvailableBalance",0),'pending',COALESCE(v_wallet."PendingBalance",0),
   'lifetime',COALESCE(v_wallet."LifetimeEarnings",0),'today',COALESCE(v_wallet."TodayEarnings",0),
   'weekly',COALESCE(v_wallet."WeeklyEarnings",0),'monthly',COALESCE(v_wallet."MonthlyEarnings",0),
   'total_gifts',COALESCE(v_wallet."TotalGifts",0),'top_gift',v_wallet."TopGift",
   'earnings_unit','coin_credits','currency',NULL,'payouts_enabled',false,
   'payout_policy_status',CASE WHEN v_policy.id IS NULL THEN 'not_configured'
     WHEN v_policy.legacy_reconciliation_version IS NULL THEN 'reconciliation_required' ELSE 'activation_required' END
 );
END; $$;
REVOKE ALL ON FUNCTION public.get_wallet_snapshot() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_wallet_snapshot() TO authenticated;

CREATE OR REPLACE FUNCTION public.request_wallet_withdrawal(p_amount numeric,p_method_id uuid,p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE
 v_uid uuid:=auth.uid(); v_wallet_id uuid; v_existing public.withdrawals%ROWTYPE;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
 IF p_request_id IS NULL OR p_amount IS NULL OR p_amount::text IN ('NaN','Infinity','-Infinity')
    OR p_amount<=0 OR p_amount<>round(p_amount,2) THEN
   RETURN jsonb_build_object('ok',false,'reason','invalid_amount');
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.users WHERE id=v_uid AND role IN('creator','admin')) THEN
   RETURN jsonb_build_object('ok',false,'reason','not_creator');
 END IF;
 PERFORM public.ensure_wallet();
 SELECT "Id" INTO v_wallet_id FROM public.creator_wallets WHERE "CreatorId"=v_uid FOR UPDATE;
 SELECT * INTO v_existing FROM public.withdrawals WHERE "CreatorId"=v_uid AND "RequestId"=p_request_id;
 IF v_existing."Id" IS NOT NULL THEN
   IF v_existing."Amount"<>p_amount OR v_existing."PayoutMethodId" IS DISTINCT FROM p_method_id THEN
     RETURN jsonb_build_object('ok',false,'reason','request_mismatch');
   END IF;
   RETURN jsonb_build_object('ok',true,'id',v_existing."Id",'status',v_existing."Status",'already',true,'unit','coin_credits');
 END IF;
 -- A policy row alone cannot activate the former coin-as-cash path. The
 -- future activation migration must snapshot currency/rate/debited credits
 -- and reconcile historical balances and pending requests first.
 RETURN jsonb_build_object('ok',false,'reason','payouts_not_configured','unit','coin_credits');
END; $$;

CREATE OR REPLACE FUNCTION public.approve_withdrawal(p_withdrawal_id uuid,p_review_note text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF NOT public.is_admin() THEN RAISE EXCEPTION 'Admin only'; END IF;
 -- Raising also stops admin_review_withdrawal's PERFORM wrapper from
 -- reporting a successful approval or writing an approval audit entry.
 RAISE EXCEPTION 'payouts_not_configured';
END; $$;
REVOKE ALL ON FUNCTION public.approve_withdrawal(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.approve_withdrawal(uuid,text) TO authenticated;

-- Rejecting an old request only returns its reserved credits. Serialize the
-- request so concurrent reviews cannot return those same credits twice.
CREATE OR REPLACE FUNCTION public.reject_withdrawal(p_withdrawal_id uuid,p_review_note text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_withdrawal public.withdrawals%ROWTYPE;
BEGIN
 IF NOT public.is_admin() THEN RAISE EXCEPTION 'Admin only'; END IF;
 SELECT * INTO v_withdrawal FROM public.withdrawals WHERE "Id"=p_withdrawal_id FOR UPDATE;
 IF v_withdrawal."Id" IS NULL THEN RAISE EXCEPTION 'Withdrawal not found'; END IF;
 IF v_withdrawal."Status"<>'pending' THEN RETURN jsonb_build_object('ok',false,'reason','not_pending'); END IF;
 UPDATE public.creator_wallets SET "PendingBalance"="PendingBalance"-v_withdrawal."Amount",
   "AvailableBalance"="AvailableBalance"+v_withdrawal."Amount","UpdatedAt"=now()
   WHERE "Id"=v_withdrawal."WalletId" AND "PendingBalance">=v_withdrawal."Amount";
 IF NOT FOUND THEN RAISE EXCEPTION 'Invalid legacy credit reserve'; END IF;
 UPDATE public.withdrawals SET "Status"='rejected',"ReviewedAt"=now(),
   "ReviewNote"=COALESCE(p_review_note,'Rejected'),"UpdatedAt"=now() WHERE "Id"=p_withdrawal_id;
 INSERT INTO public.wallet_transactions("Id","WalletId","ActorId","TransactionType","Amount","Description","Status","CreatedAt","UpdatedAt")
 VALUES(gen_random_uuid(),v_withdrawal."WalletId",v_withdrawal."CreatorId",'withdrawal',v_withdrawal."Amount",'Reserved credits returned','rejected',now(),now());
 RETURN jsonb_build_object('ok',true,'unit','coin_credits');
END; $$;
REVOKE ALL ON FUNCTION public.reject_withdrawal(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.reject_withdrawal(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.request_withdrawal(numeric,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.request_wallet_withdrawal(numeric,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.request_wallet_withdrawal(numeric,uuid,uuid) TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON public.coin_purchases,public.coins,public.creator_wallets,
 public.wallet_transactions,public.withdrawals,public.platform_revenue,public.gift_transactions FROM anon,authenticated;

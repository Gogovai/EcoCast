CREATE OR REPLACE FUNCTION public.complete_paystack_charge(p_reference text, p_amount_cents integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  FOR UPDATE;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.provider <> 'paystack' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_mismatch');
  END IF;
  IF v_purchase.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;
  IF p_amount_cents IS NULL OR p_amount_cents <= 0
     OR p_amount_cents IS DISTINCT FROM v_purchase.amount_cents THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'amount_mismatch');
  END IF;

  INSERT INTO public.coins (
    "Id","UserId","Balance","Diamonds","TotalPurchased","TotalSpent",
    "Currency","LastUpdatedAt","CreatedAt","UpdatedAt"
  )
  VALUES (gen_random_uuid(),v_purchase.user_id,0,0,0,0,'USD',now(),now(),now())
  ON CONFLICT ("UserId") DO NOTHING;

  SELECT "Id" INTO v_coins_id
  FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + v_purchase.coin_amount,
      "TotalPurchased" = "TotalPurchased" + v_purchase.coin_amount,
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'completed'
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,v_purchase.user_id,'topUp',
    v_purchase.coin_amount,'paystack:' || p_reference,'completed',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins', v_purchase.coin_amount);
END;
$function$;

CREATE OR REPLACE FUNCTION public.refund_paystack_charge(p_reference text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  FOR UPDATE;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.provider <> 'paystack' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_mismatch');
  END IF;
  -- A full refund can arrive before charge.success. Closing the pending
  -- purchase prevents a later success delivery from crediting refunded coins.
  IF v_purchase.status = 'pending' THEN
    UPDATE public.coin_purchases
    SET status = 'refunded', refunded_at = now()
    WHERE id = v_purchase.id;
    RETURN jsonb_build_object('ok', true, 'coins_reversed', 0);
  END IF;
  IF v_purchase.status <> 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  SELECT "Id" INTO v_coins_id
  FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = greatest("Balance" - v_purchase.coin_amount, 0),
      "TotalPurchased" = greatest("TotalPurchased" - v_purchase.coin_amount, 0),
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'refunded', refunded_at = now()
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,v_purchase.user_id,'refund',
    v_purchase.coin_amount,'refund:' || p_reference,'refunded',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins_reversed', v_purchase.coin_amount);
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_paystack_charge(text, integer), public.refund_paystack_charge(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_paystack_charge(text, integer), public.refund_paystack_charge(text) TO service_role;

CREATE OR REPLACE FUNCTION public.admin_review_withdrawal(p_withdrawal_id uuid, p_approve boolean, p_note text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  result jsonb;
BEGIN
  IF public.has_admin_permission('admin') IS NOT TRUE THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  IF p_approve THEN
    result := public.approve_withdrawal(p_withdrawal_id, p_note);
  ELSE
    result := public.reject_withdrawal(p_withdrawal_id, p_note);
  END IF;

  IF (result->>'ok')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'Withdrawal has already been reviewed';
  END IF;

  PERFORM public.log_admin_action(
    'finance.withdrawal', 'withdrawal', p_withdrawal_id::text,
    jsonb_build_object('approved', p_approve, 'note', p_note)
  );
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_withdrawal(p_withdrawal_id uuid, p_review_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_withdrawal public.withdrawals%ROWTYPE;
BEGIN
  IF public.is_admin() IS NOT TRUE THEN RAISE EXCEPTION 'Admin only'; END IF;

  SELECT * INTO v_withdrawal FROM public.withdrawals
  WHERE "Id" = p_withdrawal_id FOR UPDATE;
  IF v_withdrawal."Id" IS NULL THEN RAISE EXCEPTION 'Withdrawal not found'; END IF;
  IF v_withdrawal."Status" <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  UPDATE public.withdrawals
  SET "Status" = 'completed', "ReviewedAt" = now(),
      "ReviewNote" = COALESCE(p_review_note, "ReviewNote"), "UpdatedAt" = now()
  WHERE "Id" = p_withdrawal_id;

  UPDATE public.creator_wallets
  SET "PendingBalance" = "PendingBalance" - v_withdrawal."Amount", "UpdatedAt" = now()
  WHERE "Id" = v_withdrawal."WalletId";

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_withdrawal."WalletId", v_withdrawal."CreatorId", 'withdrawal',
          v_withdrawal."Amount", 'Withdrawal completed', 'completed', now(), now());

  RETURN jsonb_build_object('ok', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_withdrawal(p_withdrawal_id uuid, p_review_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_withdrawal public.withdrawals%ROWTYPE;
BEGIN
  IF public.is_admin() IS NOT TRUE THEN RAISE EXCEPTION 'Admin only'; END IF;

  SELECT * INTO v_withdrawal FROM public.withdrawals
  WHERE "Id" = p_withdrawal_id FOR UPDATE;
  IF v_withdrawal."Id" IS NULL THEN RAISE EXCEPTION 'Withdrawal not found'; END IF;
  IF v_withdrawal."Status" <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  UPDATE public.withdrawals
  SET "Status" = 'rejected', "ReviewedAt" = now(),
      "ReviewNote" = COALESCE(p_review_note, 'Rejected'), "UpdatedAt" = now()
  WHERE "Id" = p_withdrawal_id;

  UPDATE public.creator_wallets
  SET "PendingBalance" = "PendingBalance" - v_withdrawal."Amount",
      "AvailableBalance" = "AvailableBalance" + v_withdrawal."Amount",
      "UpdatedAt" = now()
  WHERE "Id" = v_withdrawal."WalletId";

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_withdrawal."WalletId", v_withdrawal."CreatorId", 'withdrawal',
          v_withdrawal."Amount", 'Withdrawal returned', 'rejected', now(), now());

  RETURN jsonb_build_object('ok', true);
END;
$function$;

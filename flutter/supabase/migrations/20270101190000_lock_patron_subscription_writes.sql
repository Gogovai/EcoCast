-- Patron subscriptions are currently missing verified coin debit and renewal
-- processing. Do not allow clients to mint active subscriptions or transaction
-- records directly. Keep read access and provide a safe owner-only cancellation RPC.
DROP POLICY IF EXISTS "Patrons manage own subscriptions" ON public.patron_subscriptions;
CREATE POLICY patron_subscriptions_select_own
ON public.patron_subscriptions
FOR SELECT
TO authenticated
USING (patron_id = (SELECT auth.uid()));

REVOKE INSERT, UPDATE, DELETE ON TABLE public.patron_subscriptions FROM PUBLIC, anon, authenticated;
REVOKE INSERT (id, patron_id, tier_id, status, started_at, next_billing_at, cancelled_at, created_at),
       UPDATE (id, patron_id, tier_id, status, started_at, next_billing_at, cancelled_at, created_at)
  ON TABLE public.patron_subscriptions FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.patron_transactions FROM PUBLIC, anon, authenticated;
REVOKE INSERT (id, subscription_id, amount_coins, status, created_at),
       UPDATE (id, subscription_id, amount_coins, status, created_at)
  ON TABLE public.patron_transactions FROM PUBLIC, anon, authenticated;

-- Gift ledger rows are written only by the server-side send_gift transaction.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.gift_transactions FROM PUBLIC, anon, authenticated;
REVOKE INSERT ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId", "CoinCost",
  "CreatorShare", "PlatformShare", "Status", "CreatedAt", "UpdatedAt"),
  UPDATE ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId", "CoinCost",
  "CreatorShare", "PlatformShare", "Status", "CreatedAt", "UpdatedAt")
  ON TABLE public.gift_transactions FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.cancel_my_patron_subscription(p_subscription_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_tier_id uuid;
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT s.tier_id, s.status
  INTO v_tier_id, v_status
  FROM public.patron_subscriptions s
  WHERE s.id = p_subscription_id
    AND s.patron_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_found');
  END IF;

  IF v_status = 'cancelled' THEN
    RETURN jsonb_build_object('ok', true, 'already_cancelled', true);
  END IF;

  UPDATE public.patron_subscriptions
  SET status = 'cancelled', cancelled_at = now()
  WHERE id = p_subscription_id
    AND patron_id = v_uid;

  IF v_status = 'active' THEN
    UPDATE public.patron_tiers
    SET patron_count = GREATEST(patron_count - 1, 0),
        updated_at = now()
    WHERE id = v_tier_id;
  END IF;

  RETURN jsonb_build_object('ok', true);
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_my_patron_subscription(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_my_patron_subscription(uuid) TO authenticated;

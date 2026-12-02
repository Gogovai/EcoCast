alter table public.coin_purchases add column refunded_cents integer not null default 0;
update public.coin_purchases set refunded_cents = amount_cents
where provider = 'paystack' and status = 'refunded' and amount_cents > 0;
alter table public.coin_purchases add constraint paystack_refund_within_purchase
  check (refunded_cents >= 0 and (refunded_cents = 0 or
    (provider = 'paystack' and amount_cents is not null and refunded_cents <= amount_cents)));

-- The input is the total of distinct processed refunds confirmed by Paystack.
-- Locking the purchase serializes settlement, retries and concurrent refund events.
create function public.reconcile_paystack_refund(p_reference text, p_total_cents integer)
returns jsonb language plpgsql security definer set search_path = pg_catalog as $$
declare
  purchase public.coin_purchases%rowtype;
  coins_due integer;
  wallet_id uuid;
begin
  select * into purchase from public.coin_purchases
    where session_id = p_reference and provider = 'paystack' for update;
  if not found then return jsonb_build_object('ok',false,'reason','purchase_not_found'); end if;
  if p_total_cents is null or p_total_cents <= 0 or purchase.amount_cents is null
     or p_total_cents > purchase.amount_cents or purchase.coin_amount <= 0 then
    return jsonb_build_object('ok',false,'reason','invalid_refund_total');
  end if;
  if purchase.status not in ('completed','refunded') or purchase.status is null then
    return jsonb_build_object('ok',false,'reason','unsettled_purchase');
  end if;
  if p_total_cents <= purchase.refunded_cents or purchase.status = 'refunded' then
    return jsonb_build_object('ok',true,'already',true);
  end if;

  -- Integer division rounds cumulative entitlements down to whole coins.
  -- Small partial refunds carry forward; reaching the original price reverses the full pack.
  coins_due := (purchase.coin_amount::bigint * p_total_cents / purchase.amount_cents)
             - (purchase.coin_amount::bigint * purchase.refunded_cents / purchase.amount_cents);
  if coins_due > 0 then
    update public.coins set "Balance" = greatest("Balance" - coins_due, 0),
      "TotalPurchased" = greatest("TotalPurchased" - coins_due, 0),
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
      where "UserId" = purchase.user_id returning "Id" into strict wallet_id;
    insert into public.wallet_transactions
      ("Id","WalletId","ActorId","TransactionType","Amount","Description","Status","CreatedAt","UpdatedAt")
    values (gen_random_uuid(),wallet_id,purchase.user_id,'refund',coins_due,
      'refund:' || p_reference || ':' || p_total_cents,'refunded',now(),now());
  end if;
  update public.coin_purchases set refunded_cents = p_total_cents,
    status = case when p_total_cents = amount_cents then 'refunded' else 'completed' end,
    refunded_at = now() where id = purchase.id;
  return jsonb_build_object('ok',true,'coins_reversed',coins_due,'refunded_cents',p_total_cents);
end;
$$;
revoke all on function public.reconcile_paystack_refund(text,integer) from public, anon, authenticated;
grant execute on function public.reconcile_paystack_refund(text,integer) to service_role;

-- Existing full-refund callers go through the same lock and only reverse the remainder.
create or replace function public.refund_paystack_charge(p_reference text)
returns jsonb language sql security definer set search_path = pg_catalog as $$
  -- Returns coins_reversed or already from the shared ledger operation.
  select public.reconcile_paystack_refund(p_reference,
    (select amount_cents from public.coin_purchases where provider='paystack' and session_id=p_reference));
$$;

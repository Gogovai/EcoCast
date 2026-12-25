-- Keep grants, ownership, search paths and all existing permission checks.
do $migration$
declare
  metrics text := pg_get_functiondef('rpc_internal.get_admin_dashboard_metrics()'::regprocedure);
  payout text := pg_get_functiondef('rpc_internal.request_withdrawal(numeric,text,text)'::regprocedure);
begin
  if position('FROM public.episodes;' in metrics) = 0 or position('p_amount < 10 THEN' in payout) = 0 then
    raise exception 'Review changed routine before applying migration';
  end if;
  metrics := replace(metrics, 'FROM public.episodes;', $sql$FROM public.episodes
    WHERE "Status" = 'published' AND "IsPublished" IS TRUE;$sql$);
  metrics := replace(metrics, $sql$WHERE "Status" = 'Pending';$sql$, $sql$WHERE lower("Status"::text) = 'pending';$sql$);
  execute metrics;
  payout := replace(payout,'p_amount < 10 THEN',
    $sql$p_amount < 100 OR p_amount::text IN ('NaN','Infinity','-Infinity')
     OR p_amount <> round(p_amount, 2) THEN$sql$);
  payout := replace(payout, 'PERFORM public.ensure_wallet();',
    $sql$-- Never reinterpret balances in another currency.
  PERFORM 1 FROM public.coins WHERE "UserId" = v_uid AND "Currency" = 'GHS' FOR SHARE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'currency_unavailable');
  END IF;
  PERFORM public.ensure_wallet();$sql$);
  if position('currency_unavailable' in payout) = 0 then raise exception 'Missing currency check'; end if;
  execute payout;
end $migration$;

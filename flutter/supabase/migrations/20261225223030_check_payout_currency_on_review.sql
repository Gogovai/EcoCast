do $migration$
declare
  financials text := pg_get_functiondef('rpc_internal.get_admin_financials()'::regprocedure);
  approval text := pg_get_functiondef('public.approve_withdrawal(uuid,text)'::regprocedure);
begin
  if position('w."Id", w."Amount", w."Status"' in financials) = 0 or position('  UPDATE public.withdrawals' in approval) = 0 then
    raise exception 'Review changed financial routines';
  end if;
  execute replace(financials, 'w."Id", w."Amount", w."Status"', 'w."Id", w."Amount", w."Currency", w."Status"');
  execute replace(approval, '  UPDATE public.withdrawals', $sql$  IF v_withdrawal."Currency" IS DISTINCT FROM 'GHS' OR v_withdrawal."Amount" < 100 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'unsupported_payout');
  END IF;

  UPDATE public.withdrawals$sql$);
end $migration$;

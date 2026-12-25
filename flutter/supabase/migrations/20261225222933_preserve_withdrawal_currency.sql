-- Preserve the payout denomination independently of future wallet changes.
alter table public.withdrawals add column "Currency" text;
update public.withdrawals w set "Currency" = c."Currency"
  from public.coins c where c."UserId" = w."CreatorId";
alter table public.withdrawals alter column "Currency" set not null;

do $migration$
declare
  payout text := pg_get_functiondef('rpc_internal.request_withdrawal(numeric,text,text)'::regprocedure);
begin
  if position('currency_unavailable' in payout) = 0
    or position('"Note", "CreatedAt", "UpdatedAt")' in payout) = 0
    or position('p_method_detail, now(), now())' in payout) = 0 then
    raise exception 'Review changed withdrawal routine';
  end if;
  payout := replace(payout, '"Note", "CreatedAt", "UpdatedAt")', '"Note", "CreatedAt", "UpdatedAt", "Currency")');
  payout := replace(payout, 'p_method_detail, now(), now())', $sql$p_method_detail, now(), now(), 'GHS')$sql$);
  execute payout;
end $migration$;

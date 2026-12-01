-- This scratch function exists only on installations where the QA fixture ran.
do $$
begin
  if to_regprocedure('ecocast_qa_1796031441766.ensure_wallet()') is not null then
    alter function ecocast_qa_1796031441766.ensure_wallet() set search_path = pg_catalog;
  end if;
end
$$;

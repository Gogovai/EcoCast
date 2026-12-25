-- pg_net is not relocatable. Reinstall the same version in one transaction.
-- Refuse a busy queue, retain response history and never cascade dependencies.
set local lock_timeout='1s';
do $move$
declare
  installed text;
  counter bigint;
  called boolean;
begin
  select extversion into installed from pg_extension
    where extname='pg_net' and extnamespace='public'::regnamespace;
  if installed is null then return; end if;
  lock table net.http_request_queue, net._http_response in access exclusive mode;
  if exists(select from net.http_request_queue) then
    raise exception 'Retry when the pg_net request queue is empty';
  end if;
  create temporary table ecocast_responses on commit drop as select * from net._http_response;
  select last_value,is_called into counter,called from net.http_request_queue_id_seq;
  drop extension pg_net restrict;
  execute format('create extension pg_net with schema extensions version %L',installed);
  insert into net._http_response select * from pg_temp.ecocast_responses;
  perform setval('net.http_request_queue_id_seq',counter,called);
  if (select count(*) from net._http_response) <> (select count(*) from pg_temp.ecocast_responses)
    or not exists(select from pg_extension where extname='pg_net'
      and extnamespace='extensions'::regnamespace and extversion=installed)
    or not has_function_privilege('postgres','net.http_post(text,jsonb,jsonb,jsonb,integer)','execute')
  then raise exception 'pg_net restoration failed'; end if;
end $move$;

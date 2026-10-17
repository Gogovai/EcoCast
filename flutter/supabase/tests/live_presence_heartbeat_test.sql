BEGIN;
SELECT plan(4);

SELECT is(
  has_function_privilege(
    'authenticated',
    'public.heartbeat_live_presence(uuid)',
    'EXECUTE'
  ),
  true,
  'authenticated users can heartbeat their own room presence'
);

SELECT is(
  has_function_privilege(
    'anon',
    'public.heartbeat_live_presence(uuid)',
    'EXECUTE'
  ),
  false,
  'anonymous users cannot heartbeat room presence'
);

SELECT is(
  has_function_privilege(
    'authenticated',
    'public.prune_stale_live_room_presence()',
    'EXECUTE'
  ),
  false,
  'authenticated users cannot prune room presence'
);

SELECT is(
  has_function_privilege(
    'service_role',
    'public.prune_stale_live_room_presence()',
    'EXECUTE'
  ),
  true,
  'the scheduled service role can prune stale room presence'
);

SELECT * FROM finish();
ROLLBACK;

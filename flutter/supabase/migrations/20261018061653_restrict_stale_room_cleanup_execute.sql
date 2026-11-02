-- Room cleanup can end every stale live room when passed a short interval.
-- It is an internal maintenance operation and must not be directly callable by
-- public API roles. SECURITY DEFINER callers such as get_live_rooms can still
-- invoke it as the function owner.
REVOKE ALL ON FUNCTION public.end_stale_rooms(interval) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO service_role;
;
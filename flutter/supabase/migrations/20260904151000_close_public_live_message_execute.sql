-- REVOKE from PUBLIC is required because anon inherits PUBLIC privileges.
REVOKE EXECUTE ON FUNCTION public.send_live_message(uuid, text, text, text, uuid) FROM PUBLIC;

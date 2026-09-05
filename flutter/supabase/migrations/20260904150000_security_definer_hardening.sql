-- EcoCast production security hardening.
-- Keep SECURITY DEFINER where the application requires server-side authority,
-- but remove accidental public execution and pin mutable search paths.

-- The reply-aware overload was accidentally executable by anon. Live chat is
-- authenticated-only, so anonymous callers must not be able to invoke it.
REVOKE EXECUTE ON FUNCTION public.send_live_message(uuid, text, text, uuid)
FROM anon;

-- Prevent role-mutable search_path resolution for the shared timestamp trigger.
ALTER FUNCTION public.set_updated_at()
SET search_path = pg_catalog;

-- Internal notification and hashtag maintenance helpers must not be exposed
-- as user-callable RPCs. Their SECURITY DEFINER trigger/RPC callers continue to
-- invoke them as the function owner; service_role retains explicit access.
DO $$
BEGIN
  IF to_regprocedure('public.notify_user(uuid,text,text,text,text,jsonb,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.notify_user(uuid,text,text,text,text,jsonb,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.notify_user(uuid,text,text,text,text,jsonb,text) TO service_role;
  END IF;

  IF to_regprocedure('public.recompute_badge(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.recompute_badge(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.recompute_badge(uuid) TO service_role;
  END IF;

  IF to_regprocedure('public.refresh_hashtag(text[])') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.refresh_hashtag(text[]) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.refresh_hashtag(text[]) TO service_role;
  END IF;

  IF to_regprocedure('public.refresh_hashtags()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.refresh_hashtags() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.refresh_hashtags() TO service_role;
  END IF;
END
$$;

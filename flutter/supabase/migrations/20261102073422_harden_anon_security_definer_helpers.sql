-- Remove public RPC access from administrative-only and trigger-only
-- SECURITY DEFINER helpers. The admin promotion function remains callable by
-- authenticated admins (its body verifies is_admin()) and service_role.
-- Trigger handlers remain attached and executable by the table owner/service
-- role, but are not exposed as anonymous/authenticated RPC endpoints.
DO $$
BEGIN
  IF to_regprocedure('public.become_creator(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.become_creator(uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION public.become_creator(uuid) TO authenticated, service_role;
  END IF;

  IF to_regprocedure('public.populate_episode_creator_id()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.populate_episode_creator_id() FROM PUBLIC, anon, authenticated;
  END IF;

  IF to_regprocedure('public.sync_podcast_episode_count()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.sync_podcast_episode_count() FROM PUBLIC, anon, authenticated;
  END IF;
END
$$;

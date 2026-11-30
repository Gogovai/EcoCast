-- Each routine accesses rows owned by the caller. Apply the table's RLS policies as well.
ALTER FUNCTION public.get_saved_searches() SECURITY INVOKER;
ALTER FUNCTION public.get_search_history() SECURITY INVOKER;
ALTER FUNCTION public.get_unread_count() SECURITY INVOKER;
ALTER FUNCTION public.rename_saved_search(bigint, text) SECURITY INVOKER;
ALTER FUNCTION public.delete_saved_search(text) SECURITY INVOKER;
ALTER FUNCTION public.delete_search_history(text) SECURITY INVOKER;
ALTER FUNCTION public.clear_search_history() SECURITY INVOKER;
ALTER FUNCTION public.clear_listening_history() SECURITY INVOKER;

-- Supabase provisions this event trigger on hosted databases.
DO $$
BEGIN
  IF to_regprocedure('public.rls_auto_enable()') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;
  END IF;
END;
$$;

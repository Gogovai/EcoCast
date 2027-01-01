-- Evaluate the session identity once per statement on these owner-only tables.
-- ALTER preserves each policy's command, roles and permissiveness.
ALTER POLICY notifications_select_own ON public.notifications
  USING ((SELECT auth.uid()) = user_id);
ALTER POLICY notifications_update_own ON public.notifications
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);
ALTER POLICY notifications_delete_own ON public.notifications
  USING ((SELECT auth.uid()) = user_id);

ALTER POLICY search_history_select_own ON public.search_history
  USING ((SELECT auth.uid()) = user_id);
ALTER POLICY search_history_insert_own ON public.search_history
  WITH CHECK ((SELECT auth.uid()) = user_id);
ALTER POLICY search_history_delete_own ON public.search_history
  USING ((SELECT auth.uid()) = user_id);

ALTER POLICY listening_history_select_own ON public.listening_history
  USING ((SELECT auth.uid()) = user_id);
ALTER POLICY listening_history_insert_own ON public.listening_history
  WITH CHECK ((SELECT auth.uid()) = user_id);
ALTER POLICY listening_history_update_own ON public.listening_history
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);
ALTER POLICY listening_history_delete_own ON public.listening_history
  USING ((SELECT auth.uid()) = user_id);

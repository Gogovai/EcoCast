-- Production migration recovered from recorded Supabase SQL; version 20261105205213.
ALTER POLICY podcasts_select_public ON public.podcasts USING (("Status" = 'published' AND "IsPublic" = true) OR "CreatorId" = (select auth.uid()));
ALTER POLICY podcasts_delete_own ON public.podcasts USING ("CreatorId" = (select auth.uid()));
ALTER POLICY podcasts_insert_own ON public.podcasts WITH CHECK ("CreatorId" = (select auth.uid()) AND (select public.is_creator()));
ALTER POLICY podcasts_update_own ON public.podcasts USING ("CreatorId" = (select auth.uid())) WITH CHECK ("CreatorId" = (select auth.uid()));

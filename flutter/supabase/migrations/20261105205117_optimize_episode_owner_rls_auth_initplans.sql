-- Production migration recovered from recorded Supabase SQL; version 20261105205117.
ALTER POLICY episodes_delete_own ON public.episodes USING ("CreatorId" = (select auth.uid()));
ALTER POLICY episodes_select_owner ON public.episodes USING ("CreatorId" = (select auth.uid()));
ALTER POLICY episodes_update_own ON public.episodes USING ("CreatorId" = (select auth.uid())) WITH CHECK ("CreatorId" = (select auth.uid()) AND ("PodcastId" IS NULL OR EXISTS (SELECT 1 FROM public.podcasts p WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = (select auth.uid()))));
ALTER POLICY episodes_insert_own ON public.episodes WITH CHECK ("CreatorId" = (select auth.uid()) AND (select public.is_creator()) AND ("PodcastId" IS NULL OR EXISTS (SELECT 1 FROM public.podcasts p WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = (select auth.uid()))));

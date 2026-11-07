-- Production migration recovered from recorded Supabase SQL; version 20261105205253.
ALTER POLICY profiles_insert_own ON public.profiles WITH CHECK (id = (select auth.uid())); ALTER POLICY profiles_update_own ON public.profiles USING (id = (select auth.uid())) WITH CHECK (id = (select auth.uid()));

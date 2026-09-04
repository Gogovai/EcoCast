-- EcoCast: self-service account deletion.
--
-- The Supabase client SDK cannot call the GoTrue admin API
-- (`auth.admin.delete_user`) directly — that endpoint is server-only.
-- This SECURITY DEFINER function is the standard client-safe path: it
-- deletes the *calling* user's row from `auth.users`. Cascading foreign
-- keys (`ON DELETE CASCADE` from `auth.users`) clean up the user's
-- profile, settings, follows, engagement and creator rows.
--
-- Security: the function only acts on `auth.uid()` (the authenticated
-- caller) and is granted exclusively to the `authenticated` role.

create or replace function public.delete_account()
returns void
language sql
security definer
set search_path = auth
as $$
  delete from auth.users where id = uid();
$$;

revoke all on function public.delete_account() from public;

grant execute on function public.delete_account() to authenticated;

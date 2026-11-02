-- `users_update_own` allowed a signed-in user to change any column on their
-- own row, including `role` and `status`. Because `is_admin()` trusts
-- `users.role = 'admin'`, that was a direct path to administrator powers
-- (and it defeated the creator-application review trigger).
--
-- Keep self-service profile fields writable (full_name, username, avatar_url)
-- but make role/status server-owned.

create or replace function public.prevent_user_privilege_escalation()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  trusted boolean;
begin
  trusted := coalesce(auth.role() = 'service_role', false)
    or current_user in ('postgres', 'service_role', 'supabase_admin')
    or coalesce(public.is_admin(), false);

  if trusted then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role is distinct from 'listener' then
      raise exception 'New accounts must start with the listener role.';
    end if;
    if new.status is distinct from 'active' then
      raise exception 'New accounts must start active.';
    end if;
  else
    if new.role is distinct from old.role then
      raise exception 'Only administrators can change account roles.';
    end if;
    if new.status is distinct from old.status then
      raise exception 'Only administrators can change account status.';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists prevent_user_privilege_escalation on public.users;

create trigger prevent_user_privilege_escalation
  before insert or update on public.users
  for each row execute function public.prevent_user_privilege_escalation();
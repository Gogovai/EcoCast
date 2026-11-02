-- The two review/privilege triggers above were declared SECURITY DEFINER.
-- Inside a definer function `current_user` is the owner (postgres), so the
-- trusted escape hatch always matched and every caller bypassed the checks.
-- They only call auth.* helpers and security-definer `is_admin()`, so run
-- them with invoker rights.

create or replace function public.prevent_creator_application_self_review()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  trusted boolean;
begin
  trusted := coalesce(auth.role() = 'service_role', false)
    or current_user in ('postgres', 'service_role', 'supabase_admin')
    or coalesce(public.is_admin(auth.uid()), false);

  if trusted then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.user_id is distinct from auth.uid()
       or new.status not in ('draft', 'submitted')
       or new.verification_status not in ('pending', 'submitted')
       or new.reviewed_by is not null
       or new.verification_reviewed_by is not null
       or new.reviewed_at is not null
       or new.verification_reviewed_at is not null
       or new.rejection_reason is not null then
      raise exception 'Creator applications may only be created as draft or submitted.';
    end if;
  else
    if new.user_id is distinct from old.user_id then
      raise exception 'Creator application ownership cannot change.';
    end if;
    if new.status is distinct from old.status
       and new.status not in ('draft', 'submitted') then
      raise exception 'Only administrators can review creator applications.';
    end if;
    if new.verification_status is distinct from old.verification_status
       and new.verification_status not in ('pending', 'submitted') then
      raise exception 'Only administrators can review creator verification.';
    end if;
    if new.reviewed_by is distinct from old.reviewed_by
       or new.verification_reviewed_by is distinct from old.verification_reviewed_by
       or new.reviewed_at is distinct from old.reviewed_at
       or new.verification_reviewed_at is distinct from old.verification_reviewed_at
       or new.rejection_reason is distinct from old.rejection_reason then
      raise exception 'Only administrators can record creator application review details.';
    end if;
  end if;

  return new;
end;
$$;

create or replace function public.prevent_user_privilege_escalation()
returns trigger
language plpgsql
security invoker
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
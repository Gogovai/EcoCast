CREATE OR REPLACE FUNCTION public.become_creator()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if exists (
    select 1 from public.users
     where id = v_uid and role in ('creator', 'admin')
  ) then
    return jsonb_build_object('success', true, 'role', 'creator', 'already', true);
  end if;

  if not exists (
    select 1 from public.creator_applications
     where user_id = v_uid and status = 'approved'
  ) then
    raise exception 'A creator application must be approved before activation.';
  end if;

  insert into public.creator_profiles (user_id)
  values (v_uid)
  on conflict (user_id) do nothing;

  update public.users set role = 'creator' where id = v_uid;

  insert into public.user_roles ("UserId", "RoleId")
  select v_uid, r."Id" from public.roles r where r."Name" = 'Creator'
  on conflict do nothing;

  return jsonb_build_object('success', true, 'role', 'creator');
end;
$function$
;
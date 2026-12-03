CREATE OR REPLACE FUNCTION public.admin_review_verification(p_user_id uuid, p_approve boolean, p_note text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  UPDATE public.creator_verification_submissions
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      review_note = p_note,
      reviewed_at = now()
  WHERE user_id = p_user_id;

  IF p_approve THEN
    UPDATE public.creator_profiles SET is_verified = true
    WHERE user_id = p_user_id;
    UPDATE public.users SET role = 'creator' WHERE id = p_user_id AND role IN ('listener','creator') AND NOT EXISTS (SELECT 1 FROM public.admin_permissions WHERE user_id = p_user_id);
  ELSE
    UPDATE public.creator_profiles SET is_verified = false
    WHERE user_id = p_user_id;
  END IF;

  PERFORM public.log_admin_action(
    'creator.verify', 'user', p_user_id::text,
    jsonb_build_object('approved', p_approve, 'note', p_note)
  );
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_set_role(p_user_id uuid, p_role text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF p_role NOT IN ('listener', 'creator') THEN
    RAISE EXCEPTION 'invalid role';
  END IF;
  IF p_user_id = auth.uid() AND p_role = 'listener' THEN
    RAISE EXCEPTION 'cannot demote self';
  END IF;

  UPDATE public.users SET role = p_role WHERE id = p_user_id AND role IN ('listener','creator') AND NOT EXISTS (SELECT 1 FROM public.admin_permissions WHERE user_id = p_user_id);
  IF NOT FOUND THEN RAISE EXCEPTION 'Staff roles require tier management or user is missing'; END IF;
  PERFORM public.log_admin_action(
    'user.set_role', 'user', p_user_id::text,
    jsonb_build_object('role', p_role)
  );
  RETURN true;
END;
$function$;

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

  update public.users set role = 'creator' where id = v_uid AND role IN ('listener','creator') AND NOT EXISTS (SELECT 1 FROM public.admin_permissions WHERE user_id = v_uid);

  insert into public.user_roles ("UserId", "RoleId")
  select v_uid, r."Id" from public.roles r where r."Name" = 'Creator'
  on conflict do nothing;

  return jsonb_build_object('success', true, 'role', 'creator');
end;
$function$;

CREATE OR REPLACE FUNCTION public.become_creator(target_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_target uuid := target_user_id;
BEGIN
  IF v_target IS NULL THEN
    RAISE EXCEPTION 'A target user is required.';
  END IF;

  IF NOT (
    coalesce(auth.role() = 'service_role', false)
    OR coalesce(public.is_admin(), false)
    OR coalesce(public.has_admin_permission('moderator'), false)
  ) THEN
    RAISE EXCEPTION 'Only authorized moderators or administrators can activate creator accounts.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.creator_applications
    WHERE user_id = v_target AND status = 'approved'
  ) THEN
    RAISE EXCEPTION 'A creator application must be approved before activation.';
  END IF;

  INSERT INTO public.creator_profiles (user_id)
  VALUES (v_target)
  ON CONFLICT (user_id) DO NOTHING;

  UPDATE public.users SET role = 'creator' WHERE id = v_target AND role IN ('listener','creator') AND NOT EXISTS (SELECT 1 FROM public.admin_permissions WHERE user_id = v_target);

  INSERT INTO public.user_roles ("UserId", "RoleId")
  SELECT v_target, r."Id"
  FROM public.roles r
  WHERE r."Name" = 'Creator'
  ON CONFLICT DO NOTHING;

  RETURN jsonb_build_object('success', true, 'role', 'creator');
END;
$function$;

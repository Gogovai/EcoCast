CREATE OR REPLACE FUNCTION public.admin_review_creator_application(
  p_application_id uuid,
  p_status public.application_status,
  p_rejection_reason text DEFAULT NULL
)
RETURNS public.creator_applications
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_application public.creator_applications%ROWTYPE;
  v_user_role text;
  v_admin_tier text;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  IF p_status NOT IN (
    'approved'::public.application_status,
    'rejected'::public.application_status,
    'requires_changes'::public.application_status
  ) THEN
    RAISE EXCEPTION 'invalid application review status';
  END IF;

  SELECT *
  INTO v_application
  FROM public.creator_applications
  WHERE application_id = p_application_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'creator application not found';
  END IF;

  UPDATE public.creator_applications
  SET status = p_status,
      reviewed_at = now(),
      reviewed_by = auth.uid(),
      rejection_reason = CASE
        WHEN p_status = 'approved'::public.application_status THEN NULL
        ELSE p_rejection_reason
      END,
      updated_at = now()
  WHERE application_id = p_application_id
  RETURNING * INTO v_application;

  IF p_status = 'approved'::public.application_status THEN
    SELECT u.role, ap.tier
    INTO v_user_role, v_admin_tier
    FROM public.users u
    LEFT JOIN public.admin_permissions ap ON ap.user_id = u.id
    WHERE u.id = v_application.user_id
    FOR UPDATE OF u;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'application user profile not found';
    END IF;

    UPDATE public.users
    SET role = CASE
      WHEN v_admin_tier IN ('admin', 'super_admin') OR v_user_role = 'admin'
        THEN 'admin'
      WHEN v_admin_tier = 'moderator' OR v_user_role = 'moderator'
        THEN 'moderator'
      ELSE 'creator'
    END
    WHERE id = v_application.user_id;

    INSERT INTO public.creator_profiles (user_id, is_verified)
    VALUES (
      v_application.user_id,
      v_application.verification_status = 'approved'::public.verification_status
    )
    ON CONFLICT (user_id) DO UPDATE
      SET is_verified = public.creator_profiles.is_verified OR EXCLUDED.is_verified,
          updated_at = now();

    INSERT INTO public.user_roles ("UserId", "RoleId")
    SELECT v_application.user_id, r."Id"
    FROM public.roles r
    WHERE r."Name" = 'Creator'
    ON CONFLICT DO NOTHING;
  END IF;

  PERFORM public.log_admin_action(
    'creator_application.review',
    'creator_application',
    p_application_id::text,
    jsonb_build_object('status', p_status)
  );

  RETURN v_application;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_creator_application(
  uuid, public.application_status, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_creator_application(
  uuid, public.application_status, text
) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_review_creator_verification(
  p_application_id uuid,
  p_status public.verification_status,
  p_notes text DEFAULT NULL
)
RETURNS public.creator_applications
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_application public.creator_applications%ROWTYPE;
  v_user_role text;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  IF p_status NOT IN (
    'approved'::public.verification_status,
    'rejected'::public.verification_status
  ) THEN
    RAISE EXCEPTION 'invalid verification review status';
  END IF;

  SELECT *
  INTO v_application
  FROM public.creator_applications
  WHERE application_id = p_application_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'creator application not found';
  END IF;

  SELECT role INTO v_user_role
  FROM public.users
  WHERE id = v_application.user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'application user profile not found';
  END IF;

  IF p_status = 'approved'::public.verification_status
      AND v_application.status <> 'approved'::public.application_status
      AND v_user_role NOT IN ('creator', 'admin') THEN
    RAISE EXCEPTION 'creator application must be approved before verification';
  END IF;

  UPDATE public.creator_applications
  SET verification_status = p_status,
      verification_reviewed_at = now(),
      verification_reviewed_by = auth.uid(),
      verification_notes = p_notes,
      updated_at = now()
  WHERE application_id = p_application_id
  RETURNING * INTO v_application;

  UPDATE public.creator_profiles
  SET is_verified = p_status = 'approved'::public.verification_status,
      updated_at = now()
  WHERE user_id = v_application.user_id;

  PERFORM public.log_admin_action(
    'creator_verification.review',
    'creator_application',
    p_application_id::text,
    jsonb_build_object('status', p_status)
  );

  RETURN v_application;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_creator_verification(
  uuid, public.verification_status, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_creator_verification(
  uuid, public.verification_status, text
) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_decide_moderation_item(
  p_queue_id uuid,
  p_decision public.moderation_decision,
  p_reason text DEFAULT NULL,
  p_notes text DEFAULT NULL
)
RETURNS public.moderation_queue
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_item public.moderation_queue%ROWTYPE;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  SELECT *
  INTO v_item
  FROM public.moderation_queue
  WHERE queue_id = p_queue_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'moderation item not found';
  END IF;

  UPDATE public.moderation_queue
  SET status = CASE p_decision
        WHEN 'approve'::public.moderation_decision
          THEN 'approved'::public.moderation_status
        WHEN 'reject'::public.moderation_decision
          THEN 'rejected'::public.moderation_status
        WHEN 'require_changes'::public.moderation_decision
          THEN 'requires_changes'::public.moderation_status
      END,
      assigned_to = COALESCE(assigned_to, auth.uid()),
      decision = p_decision,
      decision_reason = p_reason,
      decision_notes = p_notes,
      reviewed_at = now(),
      reviewed_by = auth.uid(),
      published_at = CASE
        WHEN p_decision = 'approve'::public.moderation_decision THEN now()
        ELSE NULL
      END,
      rejected_at = CASE
        WHEN p_decision = 'reject'::public.moderation_decision THEN now()
        ELSE NULL
      END,
      updated_at = now()
  WHERE queue_id = p_queue_id
  RETURNING * INTO v_item;

  PERFORM public.log_admin_action(
    'moderation_queue.review',
    'moderation_queue',
    p_queue_id::text,
    jsonb_build_object('decision', p_decision, 'reason', p_reason)
  );

  RETURN v_item;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_decide_moderation_item(
  uuid, public.moderation_decision, text, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_decide_moderation_item(
  uuid, public.moderation_decision, text, text
) TO authenticated;

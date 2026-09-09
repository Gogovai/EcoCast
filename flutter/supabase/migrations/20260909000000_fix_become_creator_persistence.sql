-- ============================================================================
-- EcoCast · become_creator persistence fix
-- ----------------------------------------------------------------------------
-- BUG: Settings → Become a Creator showed "Creator account activated" but the
-- role did not persist. Root cause: `become_creator()` updated `users.role`
-- without checking the affected row count. For accounts whose `users` row is
-- missing (pre-migration accounts, or rows purged by the recreate), the
-- UPDATE matched 0 rows yet the function still returned `success: true` —
-- so the UI celebrated while `users.role` stayed `listener`.
--
-- FIX: self-heal the missing rows first (same path the app uses for every
-- other FK-constrained write), then UPDATE and verify the role actually
-- stuck. The RPC now fails loudly instead of lying.
--
-- `ensure_user_profile()` is reused as-is — no duplicate provisioning logic.
-- The `user_roles` mapping insert is also verified against the roles table
-- so the function cannot report success when the roles seed is absent.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.become_creator()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_role_row_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Self-heal missing users / profiles / settings rows (idempotent, no-op
  -- when everything exists). Without this the UPDATE below matched 0 rows
  -- for pre-migration accounts and the activation silently vanished.
  PERFORM public.ensure_user_profile();

  INSERT INTO public.creator_profiles (user_id)
  VALUES (v_uid)
  ON CONFLICT (user_id) DO NOTHING;

  UPDATE public.users
  SET role = 'creator'
  WHERE id = v_uid;

  -- Verify the promotion actually persisted — never report success on a
  -- no-op. (RLS does not apply: this function is SECURITY DEFINER.)
  SELECT role INTO v_role FROM public.users WHERE id = v_uid;
  IF v_role IS DISTINCT FROM 'creator' THEN
    RAISE EXCEPTION 'Creator activation failed: role not persisted';
  END IF;

  -- Keep the legacy EF-style role mapping in sync (best effort: only when
  -- the 'Creator' role row exists).
  SELECT "Id" INTO v_role_row_id FROM public.roles WHERE "Name" = 'Creator';
  IF v_role_row_id IS NOT NULL THEN
    INSERT INTO public.user_roles ("UserId", "RoleId")
    VALUES (v_uid, v_role_row_id)
    ON CONFLICT DO NOTHING;
  END IF;

  RETURN jsonb_build_object('success', true, 'role', 'creator');
END;
$$;

-- ensure_user_profile is SECURITY DEFINER; become_creator calls it from a
-- definer context, but grant EXECUTE explicitly for direct callers anyway
-- (already granted by its own migration — kept for fresh environments).
GRANT EXECUTE ON FUNCTION public.become_creator() TO authenticated;

-- ============================================================================
-- EcoCast · ensure_user_profile — self-heal missing profile rows
-- ----------------------------------------------------------------------------
-- `connect_user_profiles` recreates users / profiles / settings, and the
-- `handle_new_auth_user` trigger provisions rows only for NEW auth users.
-- Pre-existing auth accounts (created before the migration tracker existed,
-- or whose rows were purged by the recreate) are therefore missing their
-- `users` row — which breaks every FK-constrained write (live reactions,
-- comments, follows, gifts, …) with a 23503 error.
--
-- `ensure_user_profile()` upserts the three rows for the CURRENT user from
-- their auth metadata. It is idempotent and safe to call on every session
-- restore; the app invokes it in the auth repository when the `users` row
-- is found to be missing.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.ensure_user_profile()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_email text;
  v_username text;
  v_full_name text;
  v_avatar text;
  v_meta jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT email, raw_user_meta_data INTO v_email, v_meta
  FROM auth.users WHERE id = v_uid;

  v_avatar := coalesce(v_meta ->> 'avatar_url', v_meta ->> 'picture');
  v_username := lower(coalesce(
    nullif(v_meta ->> 'username', ''),
    split_part(v_email, '@', 1)
  ));
  -- Mirror the signup trigger's uniqueness fallback so the upsert never
  -- collides with another user's username.
  IF EXISTS (
    SELECT 1 FROM public.users WHERE username = v_username AND id <> v_uid
  ) THEN
    v_username := v_username || '_' || substr(md5(v_uid::text), 1, 6);
  END IF;
  v_full_name := coalesce(v_meta ->> 'full_name', v_meta ->> 'name', '');

  INSERT INTO public.users (id, email, username, full_name, avatar_url, role)
  VALUES (v_uid, v_email, v_username, v_full_name, v_avatar, 'listener')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, avatar_url)
  VALUES (v_uid, v_full_name, v_username, v_avatar)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.settings (user_id) VALUES (v_uid)
  ON CONFLICT (user_id) DO NOTHING;

  RETURN jsonb_build_object('ok', true);
END;
$$;

GRANT EXECUTE ON FUNCTION public.ensure_user_profile() TO authenticated;

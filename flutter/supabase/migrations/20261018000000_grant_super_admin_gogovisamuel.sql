-- Migration: grant super_admin to gogovisamuel622@gmail.com.
-- NOTE: This file only prepares a safe INSERT; run it yourself against the
-- target Postgres / Supabase instance with appropriate credentials. I will
-- not run it against any remote database.
BEGIN;

-- Look up the user id for the email (case-insensitive).
DO $$
DECLARE
  v_uid uuid;
BEGIN
  SELECT id INTO v_uid
  FROM public.users
  WHERE lower(trim(email)) = lower('gogovisamuel622@gmail.com')
  LIMIT 1;

  IF v_uid IS NULL THEN
    RAISE NOTICE 'No user found for email %', 'gogovisamuel622@gmail.com';
    RETURN;
  END IF;

  INSERT INTO public.admin_permissions (user_id, tier, granted_by)
  VALUES (v_uid, 'super_admin', NULL)
  ON CONFLICT (user_id) DO UPDATE SET tier = EXCLUDED.tier;

  UPDATE public.users SET role = 'admin' WHERE id = v_uid;
  RAISE NOTICE 'Ensured super_admin for % (user id %)', 'gogovisamuel622@gmail.com', v_uid;
END;
$$;

COMMIT;

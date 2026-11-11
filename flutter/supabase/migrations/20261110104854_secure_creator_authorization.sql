-- User-editable signup metadata must never assign application privileges.
-- Creator activation remains behind the approved-application/admin RPCs.
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_username text;
  v_avatar text;
BEGIN
  v_avatar := coalesce(
    new.raw_user_meta_data ->> 'avatar_url',
    new.raw_user_meta_data ->> 'picture'
  );
  v_username := lower(coalesce(
    nullif(new.raw_user_meta_data ->> 'username', ''),
    split_part(new.email, '@', 1)
  ));
  -- Keep usernames unique across the platform.
  IF EXISTS (SELECT 1 FROM public.users WHERE username = v_username) THEN
    v_username := v_username || '_' || substr(md5(new.id::text), 1, 6);
  END IF;

  INSERT INTO public.users (id, email, username, full_name, avatar_url, role)
  VALUES (
    new.id,
    new.email,
    v_username,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
    v_avatar,
    'listener'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, avatar_url)
  VALUES (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
    v_username,
    v_avatar
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.settings (user_id) VALUES (new.id)
  ON CONFLICT (user_id) DO NOTHING;

  -- Default Listener role in the legacy roles table.
  INSERT INTO public.user_roles ("UserId", "RoleId")
  SELECT new.id, r."Id" FROM public.roles r WHERE r."Name" = 'Listener'
  ON CONFLICT DO NOTHING;

  RETURN new;
END;
$$;

-- RLS restricts rows, not fields. Only the server may assign verification
-- badges or paid entitlements. Keep the exact creator settings fields used
-- by CreatorProfileRepository writable, including user_id for its upsert.
-- Revoking table privileges first is essential: table-level grants override
-- any narrower column-level revocations.
REVOKE INSERT, UPDATE ON public.creator_profiles FROM PUBLIC, anon, authenticated;
REVOKE INSERT (is_verified, premium_verified, premium_until, created_at, updated_at),
       UPDATE (is_verified, premium_verified, premium_until, created_at, updated_at)
  ON public.creator_profiles FROM PUBLIC, anon, authenticated;
GRANT INSERT (user_id, categories, languages, social_links, donation_links,
              podcast_links, followers_settings, visibility_settings),
      UPDATE (user_id, categories, languages, social_links, donation_links,
              podcast_links, followers_settings, visibility_settings)
  ON public.creator_profiles TO authenticated;

-- Trigger-only helper; callers do not need direct RPC execution rights.
REVOKE EXECUTE ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;


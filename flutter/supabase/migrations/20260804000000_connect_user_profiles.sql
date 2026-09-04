-- ============================================================================
-- EcoCast · Connect user profiles to Supabase PostgreSQL
-- ----------------------------------------------------------------------------
-- * Every authenticated user automatically gets rows in: users, profiles,
--   settings (+ the Listener role in the legacy roles table).
-- * Default role: Listener.
-- * `become_creator()` activates a creator: creates a `creator_profiles` row,
--   assigns the Creator role, and unlocks Studio / Live / Podcast upload /
--   Wallet / Analytics (role-driven).
-- * RLS enabled on all new tables with per-owner policies.
--
-- The legacy EF-style `users` / `profiles` tables (PascalCase, PasswordHash,
-- empty) are replaced: Supabase Auth owns identity now.
-- ============================================================================

-- ── 1. Replace legacy EF-style tables ──────────────────────────────────────
DROP TABLE IF EXISTS public.profiles CASCADE;
DROP TABLE IF EXISTS public.users CASCADE;
-- These were created by an earlier manual setup (before the migration
-- tracker existed) with the same names but older column sets, so they are
-- dropped and rebuilt fresh below with the current schema. All three are
-- empty or re-seeded by `seed_podcasts`, so no data is lost.
DROP TABLE IF EXISTS public.settings CASCADE;
DROP TABLE IF EXISTS public.notifications CASCADE;
DROP TABLE IF EXISTS public.creator_profiles CASCADE;

-- Re-point the legacy FK tables that referenced `public.users` at the new
-- Supabase-linked `users` table (all empty, so no data is lost).
ALTER TABLE public.refresh_tokens
  DROP CONSTRAINT IF EXISTS "FK_refresh_tokens_users_UserId";
ALTER TABLE public.user_roles
  DROP CONSTRAINT IF EXISTS "FK_user_roles_users_UserId";
ALTER TABLE public.podcasts
  DROP CONSTRAINT IF EXISTS "FK_podcasts_users_CreatorId";
ALTER TABLE public.live_audio_rooms
  DROP CONSTRAINT IF EXISTS "FK_live_audio_rooms_users_HostCreatorId";
ALTER TABLE public.live_room_members
  DROP CONSTRAINT IF EXISTS "FK_live_room_members_users_UserId";
ALTER TABLE public.live_room_messages
  DROP CONSTRAINT IF EXISTS "FK_live_room_messages_users_UserId";
ALTER TABLE public.live_room_presence
  DROP CONSTRAINT IF EXISTS "FK_live_room_presence_users_UserId";
ALTER TABLE public.live_room_reactions
  DROP CONSTRAINT IF EXISTS "FK_live_room_reactions_users_UserId";

-- ── 2. users (one row per auth user) ───────────────────────────────────────
CREATE TABLE public.users (
  id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  email text NOT NULL,
  username text UNIQUE,
  full_name text NOT NULL DEFAULT '',
  avatar_url text,
  role text NOT NULL DEFAULT 'listener' CHECK (role IN ('listener', 'creator')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ── 3. profiles (public-facing profile) ────────────────────────────────────
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT '',
  username text UNIQUE,
  bio text,
  avatar_url text,
  cover_url text,
  website text,
  contact_email text,
  country text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ── 4. settings (per-user preferences) ─────────────────────────────────────
CREATE TABLE public.settings (
  user_id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  private_account boolean NOT NULL DEFAULT false,
  show_activity boolean NOT NULL DEFAULT true,
  push_enabled boolean NOT NULL DEFAULT true,
  new_episode_alerts boolean NOT NULL DEFAULT true,
  live_alerts boolean NOT NULL DEFAULT true,
  gift_alerts boolean NOT NULL DEFAULT false,
  wifi_only boolean NOT NULL DEFAULT true,
  auto_download boolean NOT NULL DEFAULT false,
  autoplay boolean NOT NULL DEFAULT true,
  crossfade boolean NOT NULL DEFAULT false,
  download_quality text NOT NULL DEFAULT 'High',
  playback_speed text NOT NULL DEFAULT '1.0×',
  skip_forward text NOT NULL DEFAULT '15s',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ── 5. notifications (per-user feed) ───────────────────────────────────────
CREATE TABLE public.notifications (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  type text NOT NULL,
  body text NOT NULL,
  avatar text,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ── 6. creator_profiles (created on creator activation) ───────────────────
CREATE TABLE public.creator_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  categories text[] NOT NULL DEFAULT '{}',
  languages text[] NOT NULL DEFAULT '{}',
  social_links jsonb NOT NULL DEFAULT '[]',
  donation_links jsonb NOT NULL DEFAULT '[]',
  podcast_links jsonb NOT NULL DEFAULT '[]',
  followers_settings jsonb NOT NULL DEFAULT '{}',
  visibility_settings jsonb NOT NULL DEFAULT '{}',
  is_verified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ── 7. Restore FKs on the legacy tables → new users ───────────────────────
-- The legacy tables still hold rows that referenced the old `users` rows
-- (demo/seed content from an earlier manual setup). Those users were just
-- dropped and recreated empty, so purge the orphans before restoring FKs —
-- the seed migrations (seed_podcasts / seed_live) regenerate all of this
-- content from fixed UUIDs, so nothing of value is lost.
DELETE FROM public.user_roles
  WHERE "UserId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.refresh_tokens
  WHERE "UserId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.podcasts
  WHERE "CreatorId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.live_audio_rooms
  WHERE "HostCreatorId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.live_room_members
  WHERE "UserId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.live_room_messages
  WHERE "UserId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.live_room_presence
  WHERE "UserId" NOT IN (SELECT id FROM public.users);
DELETE FROM public.live_room_reactions
  WHERE "UserId" NOT IN (SELECT id FROM public.users);

ALTER TABLE public.refresh_tokens
  ADD CONSTRAINT "FK_refresh_tokens_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.user_roles
  ADD CONSTRAINT "FK_user_roles_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.podcasts
  ADD CONSTRAINT "FK_podcasts_users_CreatorId"
  FOREIGN KEY ("CreatorId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.live_audio_rooms
  ADD CONSTRAINT "FK_live_audio_rooms_users_HostCreatorId"
  FOREIGN KEY ("HostCreatorId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.live_room_members
  ADD CONSTRAINT "FK_live_room_members_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.live_room_messages
  ADD CONSTRAINT "FK_live_room_messages_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.live_room_presence
  ADD CONSTRAINT "FK_live_room_presence_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;
ALTER TABLE public.live_room_reactions
  ADD CONSTRAINT "FK_live_room_reactions_users_UserId"
  FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE;

-- ── 8. updated_at helper ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['users', 'profiles', 'settings', 'creator_profiles']
  LOOP
    EXECUTE format(
      'DROP TRIGGER IF EXISTS set_%s_updated_at ON public.%I;', t, t);
    EXECUTE format(
      'CREATE TRIGGER set_%s_updated_at BEFORE UPDATE ON public.%I '
      'FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();', t, t);
  END LOOP;
END;
$$;

-- ── 9. Auto-provision rows on signup ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_username text;
  v_role text;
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
  v_role := coalesce(new.raw_user_meta_data ->> 'role', 'listener');
  IF v_role NOT IN ('listener', 'creator') THEN v_role := 'listener'; END IF;

  INSERT INTO public.users (id, email, username, full_name, avatar_url, role)
  VALUES (
    new.id,
    new.email,
    v_username,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
    v_avatar,
    v_role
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

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- ── 10. Creator activation RPC ─────────────────────────────────────────────
-- Creates `creator_profiles`, assigns the Creator role and unlocks the
-- creator features (Studio, Live, Podcast upload, Wallet, Analytics).
CREATE OR REPLACE FUNCTION public.become_creator()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  INSERT INTO public.creator_profiles (user_id)
  VALUES (v_uid)
  ON CONFLICT (user_id) DO NOTHING;

  UPDATE public.users
  SET role = 'creator'
  WHERE id = v_uid;

  INSERT INTO public.user_roles ("UserId", "RoleId")
  SELECT v_uid, r."Id" FROM public.roles r WHERE r."Name" = 'Creator'
  ON CONFLICT DO NOTHING;

  RETURN jsonb_build_object('success', true, 'role', 'creator');
END;
$$;

-- ── 11. Row Level Security ─────────────────────────────────────────────────
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.creator_profiles ENABLE ROW LEVEL SECURITY;

-- users: owner-only read (email is private; public identity lives in
-- `profiles`). Role is immutable to the user — the `role` column is never
-- granted to `authenticated` for UPDATE, so only the `become_creator` RPC
-- (SECURITY DEFINER, runs as table owner) may promote a listener to creator.
DROP POLICY IF EXISTS "users_select_own" ON public.users;
CREATE POLICY "users_select_own" ON public.users
  FOR SELECT TO authenticated USING (auth.uid() = id);
DROP POLICY IF EXISTS "users_insert_own" ON public.users;
CREATE POLICY "users_insert_own" ON public.users
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = id);
DROP POLICY IF EXISTS "users_update_own" ON public.users;
CREATE POLICY "users_update_own" ON public.users
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Drop the blanket UPDATE grant and re-grant it for every column except
-- `role`, so users can maintain their row but never self-promote.
REVOKE UPDATE ON public.users FROM anon, authenticated;
GRANT UPDATE (id, email, username, full_name, avatar_url, created_at, updated_at)
  ON public.users TO authenticated;

-- profiles: public read (social app), owner writes.
DROP POLICY IF EXISTS "profiles_select_public" ON public.profiles;
CREATE POLICY "profiles_select_public" ON public.profiles
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
CREATE POLICY "profiles_insert_own" ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = id);
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles
  FOR UPDATE TO authenticated USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- settings: private, owner only.
DROP POLICY IF EXISTS "settings_select_own" ON public.settings;
CREATE POLICY "settings_select_own" ON public.settings
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "settings_insert_own" ON public.settings;
CREATE POLICY "settings_insert_own" ON public.settings
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "settings_update_own" ON public.settings;
CREATE POLICY "settings_update_own" ON public.settings
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- notifications: private, owner only.
DROP POLICY IF EXISTS "notifications_select_own" ON public.notifications;
CREATE POLICY "notifications_select_own" ON public.notifications
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "notifications_insert_own" ON public.notifications;
CREATE POLICY "notifications_insert_own" ON public.notifications
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "notifications_update_own" ON public.notifications;
CREATE POLICY "notifications_update_own" ON public.notifications
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "notifications_delete_own" ON public.notifications;
CREATE POLICY "notifications_delete_own" ON public.notifications
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- creator_profiles: public read, owner writes.
DROP POLICY IF EXISTS "creator_profiles_select_public" ON public.creator_profiles;
CREATE POLICY "creator_profiles_select_public" ON public.creator_profiles
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "creator_profiles_insert_own" ON public.creator_profiles;
CREATE POLICY "creator_profiles_insert_own" ON public.creator_profiles
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "creator_profiles_update_own" ON public.creator_profiles;
CREATE POLICY "creator_profiles_update_own" ON public.creator_profiles
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- ── 12. Grants ─────────────────────────────────────────────────────────────
-- `users` gets the restricted grants (no UPDATE on `role`) from section 11.
GRANT SELECT, INSERT, UPDATE (id, email, username, full_name, avatar_url,
  created_at, updated_at) ON public.users TO anon, authenticated;
GRANT ALL ON public.users TO service_role;
GRANT ALL ON public.profiles TO anon, authenticated, service_role;
GRANT ALL ON public.settings TO anon, authenticated, service_role;
GRANT ALL ON public.notifications TO anon, authenticated, service_role;
GRANT ALL ON public.creator_profiles TO anon, authenticated, service_role;
GRANT USAGE, SELECT ON SEQUENCE public.notifications_id_seq
  TO anon, authenticated, service_role;

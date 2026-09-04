-- EcoCast — Sprint 10: Settings & Preferences
--
-- Extends the per-user `settings` table with the full preference surface
-- (notifications, privacy, playback, downloads, appearance, security,
-- accessibility), adds `blocked_users`, and provides owner-scoped RPCs:
--   • save_settings(jsonb)     — server-validated partial update
--   • change_username(text)    — unique + format-validated username change
--   • export_account_data()    — GDPR-style archive of the caller's data
--   • clear_account_data(text) — destructive per-area reset (search history,
--                                playback history, notifications)
--
-- All RPCs are SECURITY DEFINER and act only on auth.uid(); none are granted
-- to anon. RLS is owner-only on every touched table.

-- ── 1. Extend settings ──────────────────────────────────────────────────

ALTER TABLE public.settings
  -- Notifications (email + granular push toggles)
  ADD COLUMN IF NOT EXISTS email_notifications boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS marketing_emails boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS new_follower_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS comment_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS reply_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS mention_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS creator_upload_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS transaction_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS withdrawal_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS verification_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS weekly_digest boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS system_announcements boolean NOT NULL DEFAULT true,
  -- Privacy
  ADD COLUMN IF NOT EXISTS show_followers boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS show_following boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS allow_messages boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS hide_playlists boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS hide_earnings boolean NOT NULL DEFAULT false,
  -- Playback
  ADD COLUMN IF NOT EXISTS gapless_playback boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS remember_position boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS normalize_volume boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS silence_trimming boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS streaming_quality text NOT NULL DEFAULT 'Auto',
  ADD COLUMN IF NOT EXISTS wifi_only_streaming boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS playback_speed text NOT NULL DEFAULT '1.0×',
  ADD COLUMN IF NOT EXISTS skip_forward text NOT NULL DEFAULT '15s',
  -- Downloads
  ADD COLUMN IF NOT EXISTS delete_finished_downloads boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS download_quality text NOT NULL DEFAULT 'High',
  -- Appearance
  ADD COLUMN IF NOT EXISTS accent_color text NOT NULL DEFAULT 'eco',
  ADD COLUMN IF NOT EXISTS dynamic_colors boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS font_scale text NOT NULL DEFAULT '100%',
  ADD COLUMN IF NOT EXISTS reduce_motion boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS high_contrast boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS compact_mode boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS language text NOT NULL DEFAULT 'English',
  -- Security (device-lock preferences; the PIN itself stays in secure local
  -- storage on-device and is never sent to the server)
  ADD COLUMN IF NOT EXISTS app_lock_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS biometric_enabled boolean NOT NULL DEFAULT false,
  -- Accessibility
  ADD COLUMN IF NOT EXISTS large_text boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS screen_reader_labels boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS color_blind_mode boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS button_scaling text NOT NULL DEFAULT '100%';

-- ── 2. blocked_users ────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.blocked_users (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  blocked_user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, blocked_user_id)
);

CREATE INDEX IF NOT EXISTS idx_blocked_users_user
  ON public.blocked_users (user_id);

ALTER TABLE public.blocked_users ENABLE ROW LEVEL SECURITY;

-- Owners manage their own block list; blocked rows are private to the owner.
DROP POLICY IF EXISTS "blocked_users_select_own" ON public.blocked_users;
CREATE POLICY "blocked_users_select_own" ON public.blocked_users
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "blocked_users_insert_own" ON public.blocked_users;
CREATE POLICY "blocked_users_insert_own" ON public.blocked_users
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "blocked_users_delete_own" ON public.blocked_users;
CREATE POLICY "blocked_users_delete_own" ON public.blocked_users
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

GRANT SELECT, INSERT, DELETE ON public.blocked_users TO authenticated;
GRANT USAGE ON SEQUENCE public.blocked_users_id_seq TO authenticated;

-- ── 3. save_settings — server-validated partial update ──────────────────

-- Whitelists every persistable key so a compromised client can never write
-- arbitrary columns (e.g. `role`, `user_id`, timestamps). Non-existent or
-- foreign keys are rejected; existing preferences merge with the patch.
CREATE OR REPLACE FUNCTION public.save_settings(p_patch jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_key text;
  v_val jsonb;
  v_allowed boolean;
  v_row public.settings%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;
  IF p_patch IS NULL OR p_patch = '{}'::jsonb THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_patch');
  END IF;

  -- Merge with existing row (create the row if missing).
  INSERT INTO public.settings (user_id)
  VALUES (v_uid)
  ON CONFLICT (user_id) DO NOTHING;
  SELECT * INTO v_row FROM public.settings WHERE user_id = v_uid;

  FOR v_key, v_val IN SELECT * FROM jsonb_each(p_patch) LOOP
    -- Only booleans and a handful of validated text enums are allowed.
    CONTINUE WHEN v_key IN ('user_id', 'created_at', 'updated_at');

    v_allowed := false;
    IF jsonb_typeof(v_val) = 'boolean' THEN
      EXECUTE format('SELECT EXISTS (SELECT 1 FROM information_schema.columns
                       WHERE table_schema = ''public''
                         AND table_name = ''settings''
                         AND column_name = %L
                         AND data_type = ''boolean'')', v_key)
        INTO v_allowed;
    ELSIF jsonb_typeof(v_val) = 'string' AND v_key IN (
      'download_quality', 'playback_speed', 'skip_forward',
      'streaming_quality', 'accent_color', 'font_scale', 'button_scaling',
      'language'
    ) THEN
      v_allowed := true;
    END IF;

    IF NOT v_allowed THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'invalid_key', 'key', v_key);
    END IF;

    EXECUTE format('UPDATE public.settings SET %I = %L WHERE user_id = %L',
                   v_key, CASE WHEN jsonb_typeof(v_val) = 'boolean'
                               THEN v_val::text ELSE v_val #>> '{}' END,
                   v_uid);
  END LOOP;

  UPDATE public.settings SET updated_at = now() WHERE user_id = v_uid;
  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.save_settings(jsonb) FROM public;
GRANT EXECUTE ON FUNCTION public.save_settings(jsonb) TO authenticated;

-- ── 4. change_username — unique + format-validated ──────────────────────

CREATE OR REPLACE FUNCTION public.change_username(p_username text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_norm text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  v_norm := lower(trim(p_username));
  IF v_norm IS NULL OR length(v_norm) < 3 OR length(v_norm) > 24 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_length');
  END IF;
  IF v_norm !~ '^[a-z0-9_.]+$' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_chars');
  END IF;

  IF EXISTS (SELECT 1 FROM public.users WHERE username = v_norm AND id <> v_uid) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'username_taken');
  END IF;

  UPDATE public.users SET username = v_norm, updated_at = now() WHERE id = v_uid;
  UPDATE public.profiles SET username = v_norm, updated_at = now() WHERE id = v_uid;
  RETURN jsonb_build_object('ok', true, 'username', v_norm);
END;
$$;

REVOKE ALL ON FUNCTION public.change_username(text) FROM public;
GRANT EXECUTE ON FUNCTION public.change_username(text) TO authenticated;

-- ── 5. export_account_data — GDPR-style archive ─────────────────────────

CREATE OR REPLACE FUNCTION public.export_account_data()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'user_id', auth.uid(),
    'exported_at', now(),
    'profile', (SELECT to_jsonb(p) FROM public.profiles p WHERE p.id = auth.uid()),
    'users', (SELECT to_jsonb(u) FROM public.users u WHERE u.id = auth.uid()),
    'settings', (SELECT to_jsonb(s) FROM public.settings s WHERE s.user_id = auth.uid()),
    'notifications', (SELECT coalesce(jsonb_agg(n ORDER BY n.created_at DESC), '[]'::jsonb)
                      FROM public.notifications n WHERE n.user_id = auth.uid()),
    'playlists', (SELECT coalesce(jsonb_agg(p), '[]'::jsonb)
                  FROM public.playlists p WHERE p.user_id = auth.uid()),
    'blocked_users', (SELECT coalesce(jsonb_agg(b.blocked_user_id), '[]'::jsonb)
                      FROM public.blocked_users b WHERE b.user_id = auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION public.export_account_data() FROM public;
GRANT EXECUTE ON FUNCTION public.export_account_data() TO authenticated;

-- ── 6. clear_account_data — destructive per-area reset ──────────────────

-- `p_area` ∈ {'search_history','playback_history','notifications','all'}.
-- Deleting listening history is owner-scoped (RLS covers the direct deletes,
-- and the table owner context guarantees the caller can only clear their own).
CREATE OR REPLACE FUNCTION public.clear_account_data(p_area text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  IF p_area IN ('playback_history', 'all') THEN
    DELETE FROM public.listening_history WHERE user_id = v_uid;
  END IF;
  IF p_area IN ('notifications', 'all') THEN
    DELETE FROM public.notifications WHERE user_id = v_uid;
  END IF;
  IF p_area IN ('search_history', 'all') THEN
    -- Search history is client-local (Hive); the RPC acknowledges the area
    -- so the app can clear its local store in the same flow.
    NULL;
  END IF;

  RETURN jsonb_build_object('ok', true, 'cleared', p_area);
END;
$$;

REVOKE ALL ON FUNCTION public.clear_account_data(text) FROM public;
GRANT EXECUTE ON FUNCTION public.clear_account_data(text) TO authenticated;

-- ── 7. String value validation (CHECK constraints) ─────────────────────
-- Enum-like preferences are validated server-side so the app can never
-- persist a value the UI can't render. Values match the option lists the
-- app offers; every column default below satisfies its constraint.

ALTER TABLE public.settings
  ADD CONSTRAINT settings_streaming_quality_check
    CHECK (streaming_quality IN ('Auto', 'Low', 'Standard', 'High')),
  ADD CONSTRAINT settings_download_quality_check
    CHECK (download_quality IN ('Low', 'Standard', 'High')),
  ADD CONSTRAINT settings_playback_speed_check
    CHECK (playback_speed IN ('0.5×', '0.75×', '1.0×', '1.25×', '1.5×', '2.0×')),
  ADD CONSTRAINT settings_skip_forward_check
    CHECK (skip_forward IN ('10s', '15s', '30s', '60s')),
  ADD CONSTRAINT settings_accent_color_check
    CHECK (accent_color IN ('eco', 'coral', 'violet', 'sky', 'gold')),
  ADD CONSTRAINT settings_font_scale_check
    CHECK (font_scale IN ('90%', '100%', '110%', '125%', '150%')),
  ADD CONSTRAINT settings_button_scaling_check
    CHECK (button_scaling IN ('90%', '100%', '110%', '125%')),
  ADD CONSTRAINT settings_language_check
    CHECK (language IN ('English', 'Español', 'Français', 'Deutsch',
                        'Português', '日本語', '中文'));

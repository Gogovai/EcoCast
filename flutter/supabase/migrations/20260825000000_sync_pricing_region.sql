-- ═════════════════════════════════════════════════════════════════════
-- Account-synced pricing region
--
-- The wallet's manual pricing-region choice (Ghana / Nigeria / Kenya /
-- Tanzania / Uganda / South Africa / US) is stored per-account in
-- `settings.pricing_region` so it follows the user across devices. The
-- device keeps its local copy (`ecocast.wallet_region`) as an offline /
-- demo fallback, but the account value wins when present.
--
--   • `settings.pricing_region` — text, ISO country code ('' = unset)
--   • `save_settings` — now whitelists `pricing_region` as a string key
-- ═════════════════════════════════════════════════════════════════════

ALTER TABLE public.settings
  ADD COLUMN IF NOT EXISTS pricing_region text NOT NULL DEFAULT '';

-- Whitelist the new string key in the validated partial-update RPC so the
-- client can persist it through the same path as other preferences.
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
      'language', 'pricing_region'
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

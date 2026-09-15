-- ============================================================================
-- EcoCast · Production safety-net migration
-- ============================================================================
-- This migration ensures that critical infrastructure exists and is
-- correctly permissioned. It is idempotent (ON CONFLICT DO NOTHING /
-- IF NOT EXISTS) so it is safe to run even if earlier migrations were
-- already applied.
-- ============================================================================

-- ── 1. Storage buckets ──────────────────────────────────────────────────────
-- Use DO blocks with IF NOT EXISTS so these are truly idempotent.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'audio') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('audio', 'audio', true, 104857600,
            ARRAY['audio/mpeg','audio/mp3','audio/mp4','audio/x-m4a','audio/ogg','audio/wav','audio/webm']);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'covers') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('covers', 'covers', true, 5242880,
            ARRAY['image/jpeg','image/png','image/webp']);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'thumbnails') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('thumbnails', 'thumbnails', true, 5242880,
            ARRAY['image/jpeg','image/png','image/webp']);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'banners') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('banners', 'banners', true, 5242880,
            ARRAY['image/jpeg','image/png','image/webp']);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'avatars') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('avatars', 'avatars', true, 5242880,
            ARRAY['image/jpeg','image/png','image/webp']);
  END IF;
END $$;

-- ── 2. Storage RLS policies (idempotent) ───────────────────────────────────
-- audio: public read, creator writes to own folder
DROP POLICY IF EXISTS "audio_select_public" ON storage.objects;
CREATE POLICY "audio_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'audio');

DROP POLICY IF EXISTS "audio_insert_own" ON storage.objects;
CREATE POLICY "audio_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "audio_update_own" ON storage.objects;
CREATE POLICY "audio_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "audio_delete_own" ON storage.objects;
CREATE POLICY "audio_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'audio' AND (storage.foldername(name))[1] = auth.uid()::text);

-- covers: public read, creator writes
DROP POLICY IF EXISTS "covers_select_public" ON storage.objects;
CREATE POLICY "covers_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'covers');

DROP POLICY IF EXISTS "covers_insert_own" ON storage.objects;
CREATE POLICY "covers_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);

-- thumbnails: public read, creator writes
DROP POLICY IF EXISTS "thumbnails_select_public" ON storage.objects;
CREATE POLICY "thumbnails_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'thumbnails');

DROP POLICY IF EXISTS "thumbnails_insert_own" ON storage.objects;
CREATE POLICY "thumbnails_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'thumbnails' AND (storage.foldername(name))[1] = auth.uid()::text);

-- avatars: public read, owner writes
DROP POLICY IF EXISTS "avatars_select_public" ON storage.objects;
CREATE POLICY "avatars_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "avatars_insert_own" ON storage.objects;
CREATE POLICY "avatars_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatars_update_own" ON storage.objects;
CREATE POLICY "avatars_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatars_delete_own" ON storage.objects;
CREATE POLICY "avatars_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

-- ── 3. Restore EXECUTE grants revoked by secure_function_grants ─────────────
-- The secure_function_grants migration (20260828) revoked EXECUTE from all
-- functions for PUBLIC + anon. This section re-grants the functions the app
-- actually calls. Safe to run repeatedly (GRANT is idempotent).

-- Live room catalog (called from Flutter on the Live tab)
GRANT EXECUTE ON FUNCTION public.get_live_rooms(text, text, uuid, integer, integer)
  TO anon, authenticated;

-- Live categories
GRANT EXECUTE ON FUNCTION public.get_live_categories()
  TO anon, authenticated;

-- Featured collections (public discover page)
GRANT EXECUTE ON FUNCTION public.get_featured_collections()
  TO anon, authenticated;

-- Live room interaction
GRANT EXECUTE ON FUNCTION public.join_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_live_message(uuid, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_live_reaction(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.heartbeat_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_to_speak(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_speaker_request(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_stage(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.invite_speaker(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_member_role(uuid, uuid, text) TO authenticated;

-- Room lifecycle
GRANT EXECUTE ON FUNCTION public.start_live_room(text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.end_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO authenticated;

-- Discover / search
GRANT EXECUTE ON FUNCTION public.get_popular_creators(integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_trending(integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_trending_searches(integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_search_suggestions(text, integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.discover_search(text, integer, integer, integer, integer, integer, integer, integer, integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_categories_with_counts() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_podcast_languages() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_discover_shelves() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_trending_hashtags(integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_filtered_podcasts(text, text, text, text, integer, integer, timestamptz, timestamptz, text, integer, integer) TO anon, authenticated;

-- Episodes / podcasts
GRANT EXECUTE ON FUNCTION public.get_episode_stats(uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_play(uuid, integer, integer) TO authenticated;

-- Profile
GRANT EXECUTE ON FUNCTION public.get_profile_stats(uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_user_profile() TO authenticated;
GRANT EXECUTE ON FUNCTION public.become_creator() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_creator() TO authenticated;

-- Settings / search
GRANT EXECUTE ON FUNCTION public.save_settings(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_search_history() TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_search_history(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_search_history(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.clear_search_history() TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_search(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_saved_searches() TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_search(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_saved_search(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rename_saved_search(bigint, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_search_pinned(text, boolean) TO authenticated;

-- Wallet / gifting
GRANT EXECUTE ON FUNCTION public.ensure_wallet() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_wallet_snapshot() TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_gift(uuid, uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_coin_packages(text) TO anon, authenticated;

-- Notifications
GRANT EXECUTE ON FUNCTION public.get_unread_count() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;
GRANT EXECUTE ON FUNCTION public.register_push_token(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unregister_push_token(text) TO authenticated;

-- Premium
GRANT EXECUTE ON FUNCTION public.has_active_premium() TO authenticated, service_role;

-- Admin
GRANT EXECUTE ON FUNCTION public.has_admin_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_admin_tier() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_admin_dashboard_metrics() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_admin_financials() TO authenticated;

-- Withdrawals
GRANT EXECUTE ON FUNCTION public.request_withdrawal(numeric, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_requests() TO authenticated;

-- Creator dashboard
GRANT EXECUTE ON FUNCTION public.get_creator_dashboard(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_personal_feed(integer, boolean) TO authenticated;

-- Comment likes
GRANT EXECUTE ON FUNCTION public.toggle_comment_like(bigint) TO authenticated;

-- ── 4. Fix end_stale_rooms UUID LIKE bug ────────────────────────────────────
-- production_hardening.sql (20260904) rewrote end_stale_rooms with the same
-- uuid !~~ text bug that was fixed in fix_end_stale_rooms.sql (20260819).
-- "HostCreatorId" is uuid; NOT LIKE on uuid fails. Cast to text.
CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '30 minutes')
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_demo boolean := false;
  v_room record;
BEGIN
  IF to_regclass('public.app_secrets') IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.app_secrets WHERE name = 'demo_mode' AND value = 'true'
    ) INTO v_demo;
  END IF;

  FOR v_room IN
    SELECT "Id" FROM public.live_audio_rooms
    WHERE "Status" = 'live'
      AND "LastHeartbeatAt" < now() - p_max_age
      AND ("HostCreatorId")::text NOT LIKE '20000000-%'
  LOOP
    UPDATE public.live_audio_rooms
    SET "Status" = 'ended', "EndedAt" = now(), "UpdatedAt" = now()
    WHERE "Id" = v_room."Id";

    DELETE FROM public.live_room_presence WHERE "RoomId" = v_room."Id";

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0, "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id";

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO authenticated, service_role;

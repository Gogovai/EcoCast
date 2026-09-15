-- ============================================================================
-- EcoCast · Connect Live Audio
-- ----------------------------------------------------------------------------
-- Extends the existing EF-style live tables (PascalCase columns) with
-- app-facing public ids, host controls (lock / slow mode / followers-only /
-- pinned message / recording metadata / host mic), a speaker-request queue,
-- bans, and creator follows (followers-only gate). Adds SECURITY DEFINER
-- RPCs for room lifecycle / join / leave / speak requests / chat gating /
-- reactions, RLS policies, and puts every live table on the
-- `supabase_realtime` publication. Repository-layer only.
-- ============================================================================

-- ── 1. App-facing public id (UI uses int room ids) ──────────────────────
ALTER TABLE public.live_audio_rooms
  ADD COLUMN IF NOT EXISTS "PublicId" bigint GENERATED ALWAYS AS IDENTITY UNIQUE;

-- ── 2. Host controls + room settings + recording metadata ───────────────
ALTER TABLE public.live_audio_rooms
  ADD COLUMN IF NOT EXISTS "IsLocked" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "HostMicMuted" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "SlowModeEnabled" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "SlowModeSeconds" integer NOT NULL DEFAULT 10,
  ADD COLUMN IF NOT EXISTS "FollowersOnly" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "PinnedMessageId" uuid,
  ADD COLUMN IF NOT EXISTS "RecordingMetadata" jsonb,
  ADD COLUMN IF NOT EXISTS "ChatMode" text NOT NULL DEFAULT 'normal'
    CHECK ("ChatMode" IN ('normal', 'slow', 'followersOnly', 'subscribersOnly', 'muted'));

ALTER TABLE public.live_room_messages
  ADD COLUMN IF NOT EXISTS "IsPinned" boolean NOT NULL DEFAULT false;

-- The legacy analytics table has NOT NULL counters with no defaults; give
-- them sensible defaults so partial upserts from the RPCs work.
ALTER TABLE public.live_room_analytics
  ALTER COLUMN "PeakListeners" SET DEFAULT 0,
  ALTER COLUMN "CurrentListeners" SET DEFAULT 0,
  ALTER COLUMN "TotalReactions" SET DEFAULT 0,
  ALTER COLUMN "TotalMessages" SET DEFAULT 0,
  ALTER COLUMN "TotalShares" SET DEFAULT 0,
  ALTER COLUMN "NewFollowers" SET DEFAULT 0,
  ALTER COLUMN "AverageWatchTime" SET DEFAULT 0,
  ALTER COLUMN "RoomDuration" SET DEFAULT 0,
  ALTER COLUMN "EngagementScore" SET DEFAULT 0,
  ALTER COLUMN "UpdatedAt" SET DEFAULT now();

-- ── 3. New tables (snake_case, as these are created fresh) ───────────────
CREATE TABLE IF NOT EXISTS public.live_speaker_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_id uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_speaker_requests_room
  ON public.live_speaker_requests (room_id, status, created_at);

CREATE TABLE IF NOT EXISTS public.live_room_bans (
  room_id uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.user_follows (
  follower_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  following_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (follower_id, following_id)
);

-- ── 4. RPCs ──────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.join_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
    RAISE EXCEPTION 'You are banned from this room';
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room."IsLocked" AND v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'This room is locked';
  END IF;

  INSERT INTO public.live_room_presence ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
  VALUES (p_room_id, v_uid, 'online', 'listener', now(), now())
  ON CONFLICT ("RoomId", "UserId") DO UPDATE SET "Status" = 'online', "LastSeen" = now();

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, 'listener', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (
    p_room_id,
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  )
  ON CONFLICT ("RoomId") DO UPDATE SET
    "CurrentListeners" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    "PeakListeners" = greatest(
      live_room_analytics."PeakListeners",
      (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
    ),
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.leave_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  DELETE FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "UserId" = v_uid;

  UPDATE public.live_room_members
  SET "LeftAt" = now(), "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL;

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener')
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners")
  VALUES (p_room_id, (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener'))
  ON CONFLICT ("RoomId") DO UPDATE SET
    "CurrentListeners" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener'),
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.start_live_room(
  p_title text,
  p_category text DEFAULT 'Other',
  p_description text DEFAULT NULL,
  p_language text DEFAULT 'English',
  p_cover_image_url text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  INSERT INTO public.live_audio_rooms (
    "HostCreatorId", "Title", "Description", "Category", "Language",
    "CoverImageUrl", "Status", "IsRecording", "SaveAsPodcast", "StartedAt"
  )
  VALUES (
    v_uid, p_title, p_description, p_category, p_language,
    p_cover_image_url, 'live', false, false, now()
  )
  RETURNING * INTO v_room;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_room."Id", v_uid, 'host', now(), false, now(), now());

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (v_room."Id", 1, 1);

  RETURN jsonb_build_object(
    'ok', true,
    'room_id', v_room."Id",
    'public_id', v_room."PublicId",
    'title', v_room."Title"
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.end_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'Only the host can end this room';
  END IF;

  UPDATE public.live_audio_rooms
  SET "Status" = 'ended', "EndedAt" = now(), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  DELETE FROM public.live_room_presence WHERE "RoomId" = p_room_id;

  UPDATE public.live_room_analytics
  SET "CurrentListeners" = 0, "RoomDuration" =
        extract(epoch from (now() - v_room."StartedAt"))::double precision,
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.request_to_speak(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  INSERT INTO public.live_speaker_requests (room_id, user_id)
  VALUES (p_room_id, v_uid);
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_speaker_request(p_room_id uuid, p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.live_speaker_requests%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid
  ) THEN RAISE EXCEPTION 'Only the host can approve speakers'; END IF;

  SELECT * INTO v_req FROM public.live_speaker_requests WHERE id = p_request_id;
  IF v_req.id IS NULL THEN RAISE EXCEPTION 'Request not found'; END IF;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE id = p_request_id;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_req.user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker') AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'user_id', v_req.user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_speaker_request(p_room_id uuid, p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid
  ) THEN RAISE EXCEPTION 'Only the host can reject speakers'; END IF;

  UPDATE public.live_speaker_requests
  SET status = 'rejected', decided_at = now()
  WHERE id = p_request_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.send_live_message(
  p_room_id uuid,
  p_message text,
  p_message_type text DEFAULT 'chat'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_last_sent timestamptz;
  v_is_host boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty');
  END IF;

  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;
  IF v_room."Status" <> 'live' THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_live'); END IF;

  v_is_host := v_room."HostCreatorId" = v_uid;

  -- Slow mode: non-host users may post at most once per interval.
  IF NOT v_is_host AND v_room."SlowModeEnabled" THEN
    SELECT max("CreatedAt") INTO v_last_sent
    FROM public.live_room_messages
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "DeletedAt" IS NULL;
    IF v_last_sent IS NOT NULL AND
       now() - v_last_sent < make_interval(secs => v_room."SlowModeSeconds") THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'slow_mode');
    END IF;
  END IF;

  -- Followers-only: non-host users must follow the host creator.
  IF NOT v_is_host AND v_room."FollowersOnly" THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  -- Chat disabled entirely (host still speaks).
  IF NOT v_is_host AND v_room."ChatMode" = 'muted' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'chat_muted');
  END IF;

  INSERT INTO public.live_room_messages ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, trim(p_message), p_message_type, now(), now());

  INSERT INTO public.live_room_analytics ("RoomId", "TotalMessages")
  VALUES (p_room_id, 1)
  ON CONFLICT ("RoomId") DO UPDATE SET
    "TotalMessages" = live_room_analytics."TotalMessages" + 1,
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.send_live_reaction(p_room_id uuid, p_reaction_type text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "Status" = 'live') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  INSERT INTO public.live_room_reactions ("Id", "RoomId", "UserId", "ReactionType", "CreatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, p_reaction_type, now());

  UPDATE public.live_audio_rooms
  SET "ReactionCount" = "ReactionCount" + 1, "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "TotalReactions")
  VALUES (p_room_id, 1)
  ON CONFLICT ("RoomId") DO UPDATE SET
    "TotalReactions" = live_room_analytics."TotalReactions" + 1,
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Host inviting a specific user onto the stage (the members table only
-- allows self-inserts, so a host invite needs a SECURITY DEFINER RPC).
CREATE OR REPLACE FUNCTION public.invite_speaker(p_room_id uuid, p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid
  ) THEN RAISE EXCEPTION 'Only the host can invite speakers'; END IF;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, p_user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker') AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$$;

-- ── 5. Grants ────────────────────────────────────────────────────────────
GRANT SELECT ON public.live_audio_rooms TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_audio_rooms TO authenticated;
GRANT SELECT ON public.live_room_analytics TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.live_room_analytics TO authenticated;
GRANT SELECT ON public.live_room_members TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_room_members TO authenticated;
GRANT SELECT ON public.live_room_messages TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_room_messages TO authenticated;
GRANT SELECT ON public.live_room_presence TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_room_presence TO authenticated;
GRANT SELECT ON public.live_room_reactions TO anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.live_room_reactions TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.live_speaker_requests TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.live_room_bans TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.user_follows TO authenticated;
GRANT SELECT ON public.user_follows TO anon;

GRANT EXECUTE ON FUNCTION public.join_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_live_room(text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.end_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_to_speak(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_live_message(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_live_reaction(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.invite_speaker(uuid, uuid) TO authenticated;

GRANT USAGE, SELECT ON SEQUENCE public."live_audio_rooms_PublicId_seq" TO authenticated;

-- ── 6. RLS policies ──────────────────────────────────────────────────────
ALTER TABLE public.live_audio_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_analytics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_presence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_reactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_speaker_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_bans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_follows ENABLE ROW LEVEL SECURITY;

-- live_audio_rooms: public reads; host manages.
DROP POLICY IF EXISTS "live_rooms_select_public" ON public.live_audio_rooms;
CREATE POLICY "live_rooms_select_public" ON public.live_audio_rooms
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "live_rooms_insert_own" ON public.live_audio_rooms;
CREATE POLICY "live_rooms_insert_own" ON public.live_audio_rooms
  FOR INSERT TO authenticated WITH CHECK ("HostCreatorId" = auth.uid());
DROP POLICY IF EXISTS "live_rooms_update_host" ON public.live_audio_rooms;
CREATE POLICY "live_rooms_update_host" ON public.live_audio_rooms
  FOR UPDATE TO authenticated USING ("HostCreatorId" = auth.uid())
  WITH CHECK ("HostCreatorId" = auth.uid());
DROP POLICY IF EXISTS "live_rooms_delete_host" ON public.live_audio_rooms;
CREATE POLICY "live_rooms_delete_host" ON public.live_audio_rooms
  FOR DELETE TO authenticated USING ("HostCreatorId" = auth.uid());

-- live_room_members: public reads; members manage own rows; host can moderate.
DROP POLICY IF EXISTS "members_select_public" ON public.live_room_members;
CREATE POLICY "members_select_public" ON public.live_room_members
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "members_insert_own" ON public.live_room_members;
CREATE POLICY "members_insert_own" ON public.live_room_members
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "members_update_host_or_own" ON public.live_room_members;
CREATE POLICY "members_update_host_or_own" ON public.live_room_members
  FOR UPDATE TO authenticated
  USING ("UserId" = auth.uid() OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_members."RoomId" AND r."HostCreatorId" = auth.uid()
  ));
DROP POLICY IF EXISTS "members_delete_host_or_own" ON public.live_room_members;
CREATE POLICY "members_delete_host_or_own" ON public.live_room_members
  FOR DELETE TO authenticated
  USING ("UserId" = auth.uid() OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_members."RoomId" AND r."HostCreatorId" = auth.uid()
  ));

-- live_room_messages: public reads; sender manages; host can moderate.
DROP POLICY IF EXISTS "messages_select_public" ON public.live_room_messages;
CREATE POLICY "messages_select_public" ON public.live_room_messages
  FOR SELECT TO anon, authenticated USING ("DeletedAt" IS NULL);
DROP POLICY IF EXISTS "messages_insert_own" ON public.live_room_messages;
CREATE POLICY "messages_insert_own" ON public.live_room_messages
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "messages_update_sender_or_host" ON public.live_room_messages;
CREATE POLICY "messages_update_sender_or_host" ON public.live_room_messages
  FOR UPDATE TO authenticated
  USING ("UserId" = auth.uid() OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_messages."RoomId" AND r."HostCreatorId" = auth.uid()
  ));
DROP POLICY IF EXISTS "messages_delete_sender_or_host" ON public.live_room_messages;
CREATE POLICY "messages_delete_sender_or_host" ON public.live_room_messages
  FOR DELETE TO authenticated
  USING ("UserId" = auth.uid() OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_messages."RoomId" AND r."HostCreatorId" = auth.uid()
  ));

-- live_room_presence: public reads; own writes.
DROP POLICY IF EXISTS "presence_select_public" ON public.live_room_presence;
CREATE POLICY "presence_select_public" ON public.live_room_presence
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "presence_insert_own" ON public.live_room_presence;
CREATE POLICY "presence_insert_own" ON public.live_room_presence
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "presence_update_own" ON public.live_room_presence;
CREATE POLICY "presence_update_own" ON public.live_room_presence
  FOR UPDATE TO authenticated USING ("UserId" = auth.uid())
  WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "presence_delete_own" ON public.live_room_presence;
CREATE POLICY "presence_delete_own" ON public.live_room_presence
  FOR DELETE TO authenticated USING ("UserId" = auth.uid());

-- live_room_reactions: public reads; own writes.
DROP POLICY IF EXISTS "reactions_select_public" ON public.live_room_reactions;
CREATE POLICY "reactions_select_public" ON public.live_room_reactions
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "reactions_insert_own" ON public.live_room_reactions;
CREATE POLICY "reactions_insert_own" ON public.live_room_reactions
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "reactions_delete_own" ON public.live_room_reactions;
CREATE POLICY "reactions_delete_own" ON public.live_room_reactions
  FOR DELETE TO authenticated USING ("UserId" = auth.uid());

-- live_speaker_requests: public reads (queue is visible); requester + host write.
DROP POLICY IF EXISTS "speaker_requests_select_public" ON public.live_speaker_requests;
CREATE POLICY "speaker_requests_select_public" ON public.live_speaker_requests
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "speaker_requests_insert_own" ON public.live_speaker_requests;
CREATE POLICY "speaker_requests_insert_own" ON public.live_speaker_requests
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "speaker_requests_update_host" ON public.live_speaker_requests;
CREATE POLICY "speaker_requests_update_host" ON public.live_speaker_requests
  FOR UPDATE TO authenticated USING (EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_speaker_requests.room_id AND r."HostCreatorId" = auth.uid()
  ));
DROP POLICY IF EXISTS "speaker_requests_delete_host" ON public.live_speaker_requests;
CREATE POLICY "speaker_requests_delete_host" ON public.live_speaker_requests
  FOR DELETE TO authenticated USING (EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_speaker_requests.room_id AND r."HostCreatorId" = auth.uid()
  ));

-- live_room_bans: host manages; banned user can read their own ban.
DROP POLICY IF EXISTS "bans_select_own_or_host" ON public.live_room_bans;
CREATE POLICY "bans_select_own_or_host" ON public.live_room_bans
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_bans.room_id AND r."HostCreatorId" = auth.uid()
  ));
DROP POLICY IF EXISTS "bans_insert_host" ON public.live_room_bans;
CREATE POLICY "bans_insert_host" ON public.live_room_bans
  FOR INSERT TO authenticated WITH CHECK (EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_bans.room_id AND r."HostCreatorId" = auth.uid()
  ));
DROP POLICY IF EXISTS "bans_delete_host" ON public.live_room_bans;
CREATE POLICY "bans_delete_host" ON public.live_room_bans
  FOR DELETE TO authenticated USING (EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_bans.room_id AND r."HostCreatorId" = auth.uid()
  ));

-- user_follows: public read (follower counts), own writes.
DROP POLICY IF EXISTS "user_follows_select_public" ON public.user_follows;
CREATE POLICY "user_follows_select_public" ON public.user_follows
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "user_follows_insert_own" ON public.user_follows;
CREATE POLICY "user_follows_insert_own" ON public.user_follows
  FOR INSERT TO authenticated WITH CHECK (follower_id = auth.uid());
DROP POLICY IF EXISTS "user_follows_delete_own" ON public.user_follows;
CREATE POLICY "user_follows_delete_own" ON public.user_follows
  FOR DELETE TO authenticated USING (follower_id = auth.uid());

-- ── 7. Realtime: add every live table to the publication ────────────────
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['live_audio_rooms', 'live_room_analytics', 'live_room_members', 'live_room_messages', 'live_room_presence', 'live_room_reactions', 'live_speaker_requests'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

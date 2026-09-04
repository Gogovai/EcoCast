-- ============================================================================
-- Phase 2.8 — Reply Persistence & Chat Hardening
-- ============================================================================
-- 1. Add ReplyToId column to live_room_messages (self-referencing FK)
-- 2. Update send_live_message RPC to accept optional p_reply_to_id
-- 3. Add Realtime publication for live_room_messages UPDATE events
-- ============================================================================

-- ── 1. ReplyToId column ──────────────────────────────────────────────
ALTER TABLE public.live_room_messages
  ADD COLUMN IF NOT EXISTS "ReplyToId" uuid;

-- Foreign key to self: the referenced message must exist.
-- ON DELETE SET NULL handles the case where a parent is hard-deleted.
ALTER TABLE public.live_room_messages
  ADD CONSTRAINT "FK_live_room_messages_reply_to"
  FOREIGN KEY ("ReplyToId") REFERENCES public.live_room_messages ("Id")
  ON DELETE SET NULL;

-- Index for efficient reply lookups.
CREATE INDEX IF NOT EXISTS "idx_live_room_messages_reply_to"
  ON public.live_room_messages ("ReplyToId")
  WHERE "ReplyToId" IS NOT NULL;

-- ── 2. Update send_live_message RPC ──────────────────────────────────
CREATE OR REPLACE FUNCTION public.send_live_message(
  p_room_id uuid,
  p_message text,
  p_message_type text DEFAULT 'chat',
  p_reply_to_id uuid DEFAULT NULL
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
  v_parent public.live_room_messages%ROWTYPE;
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

  -- ── Reply validation ──────────────────────────────────────────────
  IF p_reply_to_id IS NOT NULL THEN
    SELECT * INTO v_parent
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id;
    IF v_parent."Id" IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_parent_missing');
    END IF;
    -- Cross-room reply injection is impossible: parent must belong to the same room.
    IF v_parent."RoomId" <> p_room_id THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  INSERT INTO public.live_room_messages ("Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, trim(p_message), p_message_type, p_reply_to_id, now(), now());

  INSERT INTO public.live_room_analytics ("RoomId", "TotalMessages")
  VALUES (p_room_id, 1)
  ON CONFLICT ("RoomId") DO UPDATE SET
    "TotalMessages" = live_room_analytics."TotalMessages" + 1,
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 3. Ensure Realtime captures UPDATE events on messages ────────────
-- The live_room_messages table should already be on the supabase_realtime
-- publication from the initial migration. Verify and add if missing.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND tablename = 'live_room_messages'
      AND schemaname = 'public'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.live_room_messages;
  END IF;
END
$$;

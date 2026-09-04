-- Phase 2.10: Add server-side message length limit to send_live_message.
-- Messages exceeding 2000 characters are rejected at the database level,
-- preventing abuse and ensuring consistent data across all clients.

CREATE OR REPLACE FUNCTION public.send_live_message(
  p_room_id uuid,
  p_message text,
  p_message_type text DEFAULT 'chat',
  p_reply_to_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_uid uuid;
  v_room record;
  v_member record;
  v_msg_type text := p_message_type;
  v_reply_user_id uuid;
  v_last_sent timestamptz;
  v_trimmed text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  -- Message length limit: 2000 characters maximum.
  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  v_trimmed := trim(p_message);
  IF length(v_trimmed) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long', 'max_length', 2000);
  END IF;

  -- Room must exist and be live.
  SELECT * INTO v_room
  FROM public.live_audio_rooms
  WHERE "Id" = p_room_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;

  IF v_room."Status" != 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  -- User must be a member.
  SELECT * INTO v_member
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Banned check.
  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = v_uid
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;

  -- Slow mode: rate limit non-host users.
  IF v_member."Role" != 'host' AND v_room."SlowModeEnabled" THEN
    SELECT "CreatedAt" INTO v_last_sent
    FROM public.live_room_messages
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "DeletedAt" IS NULL
    ORDER BY "CreatedAt" DESC
    LIMIT 1;
    IF v_last_sent IS NOT NULL AND
       now() - v_last_sent < make_interval(secs => v_room."SlowModeSeconds") THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'slow_mode');
    END IF;
  END IF;

  -- Followers-only: non-host users must follow the host creator.
  IF v_member."Role" != 'host' AND v_room."FollowersOnly" THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  -- Reply validation: parent message must exist in the same room.
  IF p_reply_to_id IS NOT NULL THEN
    SELECT "UserId" INTO v_reply_user_id
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id AND "RoomId" = p_room_id;

    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  -- Insert the message.
  INSERT INTO public.live_room_messages (
    "Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt"
  ) VALUES (
    gen_random_uuid(), p_room_id, v_uid, v_trimmed, v_msg_type,
    p_reply_to_id, now(), now()
  );

  -- Bump analytics.
  UPDATE public.live_room_analytics
  SET "TotalMessages" = "TotalMessages" + 1,
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

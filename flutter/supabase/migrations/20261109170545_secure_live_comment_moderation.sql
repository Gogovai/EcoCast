-- Live comment mutations are checked operations, not arbitrary row updates.
-- Deletion emits a scrubbed tombstone so Realtime can remove the bubble on
-- every client while the previous comment text stays inaccessible.

REVOKE INSERT, UPDATE, DELETE ON public.live_room_messages FROM PUBLIC, anon, authenticated;
DO $$
DECLARE column_name text;
BEGIN
  FOR column_name IN SELECT a.attname FROM pg_attribute a
    WHERE a.attrelid = 'public.live_room_messages'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped
  LOOP
    EXECUTE format('REVOKE UPDATE (%I) ON public.live_room_messages FROM PUBLIC, anon, authenticated', column_name);
    EXECUTE format('REVOKE INSERT (%I) ON public.live_room_messages FROM PUBLIC, anon, authenticated', column_name);
  END LOOP;
END $$;
DROP POLICY IF EXISTS messages_update_sender_or_host ON public.live_room_messages;
DROP POLICY IF EXISTS messages_delete_sender_or_host ON public.live_room_messages;
DROP POLICY IF EXISTS messages_select_public ON public.live_room_messages;
CREATE POLICY messages_select_public ON public.live_room_messages FOR SELECT
  USING ("DeletedAt" IS NULL OR ("MessageType" = 'deleted' AND "Message" = '' AND "ReplyToId" IS NULL));

CREATE OR REPLACE FUNCTION public.moderate_live_message(
  p_room_id uuid, p_message_id uuid, p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  caller uuid := auth.uid();
  room public.live_audio_rooms%ROWTYPE;
  message public.live_room_messages%ROWTYPE;
  member_role text;
  staff boolean;
BEGIN
  IF caller IS NULL THEN RETURN jsonb_build_object('ok',false,'reason','not_authenticated'); END IF;
  IF p_action IS NULL OR p_action NOT IN ('pin','unpin','delete') THEN
    RETURN jsonb_build_object('ok',false,'reason','invalid_action');
  END IF;
  -- One room lock serializes simultaneous pin/unpin/delete operations.
  SELECT * INTO room FROM public.live_audio_rooms WHERE "Id"=p_room_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'reason','room_not_found'); END IF;
  SELECT "Role" INTO member_role FROM public.live_room_members
    WHERE "RoomId"=p_room_id AND "UserId"=caller AND "LeftAt" IS NULL
    ORDER BY "JoinedAt" DESC LIMIT 1;
  staff := room."HostCreatorId"=caller OR coalesce(member_role IN ('host','co_host','moderator'),false);
  SELECT * INTO message FROM public.live_room_messages
    WHERE "Id"=p_message_id AND "RoomId"=p_room_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'reason','comment_not_found'); END IF;
  IF NOT staff AND NOT (p_action='delete' AND message."UserId"=caller AND member_role IS NOT NULL) THEN
    RETURN jsonb_build_object('ok',false,'reason','not_allowed');
  END IF;
  IF message."DeletedAt" IS NOT NULL THEN
    RETURN jsonb_build_object('ok',p_action='delete','reason','comment_deleted');
  END IF;
  IF p_action='delete' THEN
    UPDATE public.live_room_messages SET "Message"='',"MessageType"='deleted',
      "ReplyToId"=NULL,"IsPinned"=false,"DeletedAt"=now(),"UpdatedAt"=now()
      WHERE "Id"=p_message_id;
    UPDATE public.live_audio_rooms SET "PinnedMessageId"=NULL,"UpdatedAt"=now()
      WHERE "Id"=p_room_id AND "PinnedMessageId"=p_message_id;
  ELSIF p_action='pin' THEN
    UPDATE public.live_room_messages SET "IsPinned"=false,"UpdatedAt"=now()
      WHERE "RoomId"=p_room_id AND "IsPinned" AND "Id"<>p_message_id;
    UPDATE public.live_room_messages SET "IsPinned"=true,"UpdatedAt"=now() WHERE "Id"=p_message_id;
    UPDATE public.live_audio_rooms SET "PinnedMessageId"=p_message_id,"UpdatedAt"=now() WHERE "Id"=p_room_id;
  ELSE
    UPDATE public.live_room_messages SET "IsPinned"=false,"UpdatedAt"=now() WHERE "Id"=p_message_id;
    UPDATE public.live_audio_rooms SET "PinnedMessageId"=NULL,"UpdatedAt"=now()
      WHERE "Id"=p_room_id AND "PinnedMessageId"=p_message_id;
  END IF;
  RETURN jsonb_build_object('ok',true,'comment_id',p_message_id);
END $$;
REVOKE ALL ON FUNCTION public.moderate_live_message(uuid,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moderate_live_message(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_live_comment_mute(
  p_room_id uuid, p_user_id uuid, p_muted boolean
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  caller uuid := auth.uid();
  owner uuid;
  caller_role text;
  target_role text;
BEGIN
  IF caller IS NULL THEN RETURN jsonb_build_object('ok',false,'reason','not_authenticated'); END IF;
  SELECT "HostCreatorId" INTO owner FROM public.live_audio_rooms WHERE "Id"=p_room_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'reason','room_not_found'); END IF;
  SELECT "Role" INTO caller_role FROM public.live_room_members
    WHERE "RoomId"=p_room_id AND "UserId"=caller AND "LeftAt" IS NULL ORDER BY "JoinedAt" DESC LIMIT 1;
  IF owner<>caller AND NOT coalesce(caller_role IN ('host','co_host','moderator'),false) THEN
    RETURN jsonb_build_object('ok',false,'reason','not_allowed');
  END IF;
  SELECT "Role" INTO target_role FROM public.live_room_members
    WHERE "RoomId"=p_room_id AND "UserId"=p_user_id AND "LeftAt" IS NULL ORDER BY "JoinedAt" DESC LIMIT 1;
  IF p_user_id IS NULL OR p_muted IS NULL OR p_user_id=caller OR p_user_id=owner OR
     coalesce(target_role IN ('host','co_host','moderator'),false) THEN
    RETURN jsonb_build_object('ok',false,'reason','not_allowed');
  END IF;
  IF p_muted THEN
    -- A mute must never downgrade an existing room ban.
    INSERT INTO public.live_room_bans(room_id,user_id,reason) VALUES(p_room_id,p_user_id,'muted')
      ON CONFLICT(room_id,user_id) DO NOTHING;
  ELSE
    DELETE FROM public.live_room_bans WHERE room_id=p_room_id AND user_id=p_user_id AND reason='muted';
  END IF;
  RETURN jsonb_build_object('ok',true);
END $$;
REVOKE ALL ON FUNCTION public.set_live_comment_mute(uuid,uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_live_comment_mute(uuid,uuid,boolean) TO authenticated;

-- Preserve the four-argument client API, enforce all gates server-side, and
-- return the stored message ID so optimistic sends can confirm by identity.
CREATE OR REPLACE FUNCTION public.send_live_message(
  p_room_id uuid,
  p_message text,
  p_message_type text DEFAULT 'chat',
  p_reply_to_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid uuid;
  v_message_id uuid := gen_random_uuid();
  v_room record;
  v_member record;
  v_reply_user_id uuid;
  v_ban_reason text;
  v_last_sent timestamptz;
  v_trimmed text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  -- System, presence, gift and deletion events are server-owned.
  IF p_message_type IS DISTINCT FROM 'chat' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_message_type');
  END IF;

  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  v_trimmed := trim(p_message);
  IF length(v_trimmed) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long', 'max_length', 2000);
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;
  IF v_room."Status" != 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  -- Sender must be an active member of the room.
  SELECT * INTO v_member
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL
  ORDER BY "JoinedAt" DESC LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Bans: a mute (reason 'muted') is NOT a ban — distinct reason returned.
  SELECT reason INTO v_ban_reason
  FROM public.live_room_bans
  WHERE room_id = p_room_id AND user_id = v_uid
  LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', false,
      'reason',
      CASE WHEN v_ban_reason = 'muted' THEN 'muted' ELSE 'banned' END
    );
  END IF;

  -- Slow mode never applies to host / co-host / speaker / moderator.
  IF v_member."Role" = 'listener' AND v_room."SlowModeEnabled" THEN
    SELECT "CreatedAt" INTO v_last_sent
    FROM public.live_room_messages
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid
    ORDER BY "CreatedAt" DESC
    LIMIT 1;
    IF v_last_sent IS NOT NULL AND
       now() - v_last_sent < make_interval(secs => v_room."SlowModeSeconds") THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'slow_mode');
    END IF;
  END IF;

  -- Chat muted by the host: listeners and speakers are silenced, staff
  -- (host / co-host / moderator) can still post.
  IF v_room."ChatMode" = 'muted'
     AND v_member."Role" IN ('listener', 'speaker') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'chat_muted');
  END IF;

  -- Followers-only: listeners must follow the host creator.
  IF v_member."Role" = 'listener' AND v_room."FollowersOnly" THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  IF v_room."ChatMode" = 'subscribersOnly'
     AND v_member."Role" NOT IN ('host','co_host','moderator')
     AND NOT EXISTS (
       SELECT 1 FROM public.fan_club_members m JOIN public.fan_club_tiers t ON t.id=m.tier_id
       WHERE m.user_id=v_uid AND t.creator_id=v_room."HostCreatorId"
         AND m.status='active' AND (m.expires_at IS NULL OR m.expires_at>now())
     ) THEN
    RETURN jsonb_build_object('ok',false,'reason','subscribers_only');
  END IF;

  -- Reply target must exist in the same room and still be visible.
  IF p_reply_to_id IS NOT NULL THEN
    SELECT "UserId" INTO v_reply_user_id
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id AND "RoomId" = p_room_id AND "DeletedAt" IS NULL;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  INSERT INTO public.live_room_messages (
    "Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt"
  ) VALUES (
    v_message_id, p_room_id, v_uid, v_trimmed, p_message_type,
    p_reply_to_id, now(), now()
  );

  UPDATE public.live_room_analytics
  SET "TotalMessages" = "TotalMessages" + 1, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'message_id', v_message_id);
END;
$$;

REVOKE ALL ON FUNCTION public.send_live_message(uuid,text,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.send_live_message(uuid,text,text,uuid) TO authenticated;

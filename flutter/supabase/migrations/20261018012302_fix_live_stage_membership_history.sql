-- Only update the current active row; historical membership rows must remain inactive.

CREATE OR REPLACE FUNCTION public.approve_speaker_request(p_room_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.live_speaker_requests%ROWTYPE;
  v_is_cohost boolean;
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;

  v_is_cohost := v_room."HostCreatorId" = v_uid OR EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL
      AND "Role" = 'co_host'
  );
  IF NOT v_is_cohost THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  SELECT * INTO v_req FROM public.live_speaker_requests WHERE id = p_request_id;
  IF v_req.id IS NULL OR v_req.room_id <> p_room_id THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'request_not_found');
  END IF;
  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  -- The requester must still be in the room.
  IF NOT EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_req.user_id AND "LeftAt" IS NULL
  ) THEN
    PERFORM public.p_release_slot(p_room_id, v_req.user_id);
    UPDATE public.live_speaker_requests
    SET status = 'cancelled', decided_at = now()
    WHERE id = p_request_id;
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Claim the seat (idempotent via the requester's held slot).
  IF NOT public.p_claim_slot(p_room_id, v_req.user_id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE id = p_request_id;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_req.user_id AND "LeftAt" IS NULL;

  UPDATE public.live_callin_slots
  SET status = 'occupied', updated_at = now()
  WHERE room_id = p_room_id AND member_user_id = v_req.user_id;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  -- Room event visible to every client through the message stream.
  INSERT INTO public.live_room_messages
    ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), p_room_id, v_req.user_id,
     public.p_display_name(v_req.user_id) || ' joined the stage', 'system', now(), now());

  RETURN jsonb_build_object('ok', true, 'user_id', v_req.user_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.invite_speaker(p_room_id uuid, p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = p_user_id
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;

  IF NOT public.p_claim_slot(p_room_id, p_user_id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  INSERT INTO public.live_room_members
    ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, p_user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id AND "LeftAt" IS NULL;

  UPDATE public.live_callin_slots
  SET status = 'occupied', updated_at = now()
  WHERE room_id = p_room_id AND member_user_id = p_user_id;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE room_id = p_room_id AND user_id = p_user_id AND status = 'pending';

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_messages
    ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), p_room_id, p_user_id,
     public.p_display_name(p_user_id) || ' joined the stage', 'system', now(), now());

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_member_role(p_room_id uuid, p_user_id uuid, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;
  IF p_role NOT IN ('listener', 'speaker', 'co_host', 'moderator') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_role');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_missing');
  END IF;
  IF v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;
  IF p_user_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_change_host');
  END IF;

  IF p_role IN ('listener', 'moderator') THEN
    UPDATE public.live_room_members
    SET "Role" = p_role, "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id AND "LeftAt" IS NULL;
    PERFORM public.p_release_slot(p_room_id, p_user_id);
  ELSE
    IF NOT EXISTS (
      SELECT 1 FROM public.live_room_members
      WHERE "RoomId" = p_room_id AND "UserId" = p_user_id
        AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL
    ) AND NOT public.p_claim_slot(p_room_id, p_user_id) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
    END IF;

    INSERT INTO public.live_room_members
      ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), p_room_id, p_user_id, p_role, now(), false, now(), now())
    ON CONFLICT DO NOTHING;

    UPDATE public.live_room_members
    SET "Role" = p_role, "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id AND "LeftAt" IS NULL;

    UPDATE public.live_callin_slots
    SET status = 'occupied', updated_at = now()
    WHERE room_id = p_room_id AND member_user_id = p_user_id;
  END IF;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$function$;
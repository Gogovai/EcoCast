-- Allow hosts to assign the moderator role without consuming a speaker slot.
CREATE OR REPLACE FUNCTION public.set_member_role(p_room_id uuid, p_user_id uuid, p_role text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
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
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;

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

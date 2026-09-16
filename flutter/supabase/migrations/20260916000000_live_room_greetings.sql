-- EcoCast live-room greetings.
-- Hosts configure one persisted message; each listener join emits it as a
-- system chat event through the existing live_room_messages Realtime flow.

ALTER TABLE public.live_audio_rooms
  ADD COLUMN IF NOT EXISTS "GreetingMessage" text NOT NULL DEFAULT '';

CREATE OR REPLACE FUNCTION public.set_live_room_greeting(
  p_room_id uuid,
  p_message text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_message text := left(trim(coalesce(p_message, '')), 160);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  UPDATE public.live_audio_rooms
  SET "GreetingMessage" = v_message, "UpdatedAt" = now()
  WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only the host can edit the room greeting';
  END IF;

  RETURN jsonb_build_object('ok', true, 'message', v_message);
END;
$$;

CREATE OR REPLACE FUNCTION public.join_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_role text := 'listener';
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'You are banned from this room';
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room."IsLocked" AND v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'This room is locked';
  END IF;
  IF v_room."HostCreatorId" = v_uid THEN v_role := 'host'; END IF;

  UPDATE public.live_room_members
  SET "LeftAt" = now(), "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL;

  INSERT INTO public.live_room_presence
    ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
  VALUES (p_room_id, v_uid, 'online', v_role, now(), now())
  ON CONFLICT ("RoomId", "UserId") DO UPDATE SET
    "Status" = 'online', "Role" = EXCLUDED."Role", "LastSeen" = now();

  INSERT INTO public.live_room_members
    ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, v_role, now(), false, now(), now());

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = (
    SELECT count(*) FROM public.live_room_presence
    WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener'
  )
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (
    p_room_id,
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener'),
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener')
  )
  ON CONFLICT ("RoomId") DO UPDATE SET
    "CurrentListeners" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener'),
    "PeakListeners" = GREATEST(
      public.live_room_analytics."PeakListeners",
      (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online' AND "Role" = 'listener')
    ),
    "UpdatedAt" = now();

  IF v_role = 'listener' AND length(v_room."GreetingMessage") > 0 THEN
    INSERT INTO public.live_room_messages
      ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
    VALUES (
      gen_random_uuid(), p_room_id, v_room."HostCreatorId",
      v_room."GreetingMessage", 'system', now(), now()
    );
  END IF;

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id, 'role', v_role);
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_live_room_greeting(uuid, text) TO authenticated;

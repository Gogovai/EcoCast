-- Fix: ListenerCount and CurrentListeners must exclude hosts (and co_hosts/speakers).
-- The previous join_live_room and leave_live_room counted ALL online presence,
-- which inflated the count by 1 because the host was always online.

-- ── join_live_room: fix listener count ──────────────────────────────────────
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
  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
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

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id, 'role', v_role);
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_live_room(uuid) TO authenticated;

-- ── leave_live_room: fix listener count ─────────────────────────────────────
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

GRANT EXECUTE ON FUNCTION public.leave_live_room(uuid) TO authenticated;

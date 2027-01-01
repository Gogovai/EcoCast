-- Limit visibility of ended-room membership/presence/requests while preserving
-- the existing live-room roster behavior. Hosts and users retain access to
-- their own historical membership/request rows.
DROP POLICY IF EXISTS members_select_public ON public.live_room_members;
CREATE POLICY members_select_room_context
ON public.live_room_members
FOR SELECT
TO authenticated
USING (
  "UserId" = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_members."RoomId"
      AND r."HostCreatorId" = (SELECT auth.uid())
  )
  OR EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_members."RoomId"
      AND r."Status" = 'live'
  )
);

DROP POLICY IF EXISTS presence_select_public ON public.live_room_presence;
CREATE POLICY presence_select_live_rooms
ON public.live_room_presence
FOR SELECT
TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_presence."RoomId"
      AND r."Status" = 'live'
  )
);

DROP POLICY IF EXISTS speaker_requests_select_public ON public.live_speaker_requests;
CREATE POLICY speaker_requests_select_room_context
ON public.live_speaker_requests
FOR SELECT
TO authenticated
USING (
  user_id = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_speaker_requests.room_id
      AND r."HostCreatorId" = (SELECT auth.uid())
  )
  OR EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_speaker_requests.room_id
      AND r."Status" = 'live'
  )
);

DROP POLICY IF EXISTS "slots readable in room context" ON public.live_callin_slots;
CREATE POLICY slots_readable_in_live_rooms
ON public.live_callin_slots
FOR SELECT
TO public
USING (
  EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = live_callin_slots.room_id
      AND r."Status" = 'live'
  )
);

-- These tables are written by trusted RPCs / Edge Functions. No client code
-- uses direct analytics writes, and bans are host-managed authenticated data.
REVOKE ALL ON TABLE public.live_room_bans FROM anon;
REVOKE ALL ON TABLE public.live_room_analytics FROM anon;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.live_room_analytics FROM authenticated;
GRANT SELECT ON TABLE public.live_room_analytics TO authenticated;

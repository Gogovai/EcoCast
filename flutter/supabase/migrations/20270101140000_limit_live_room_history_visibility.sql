-- Restrict historical membership/presence/request visibility while preserving
-- the existing live-room roster behavior, including rooms readable by anon.
-- The helper returns only a room's live/ended state and bypasses RLS safely.
CREATE OR REPLACE FUNCTION public.is_live_room_for_policy(p_room_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = p_room_id
      AND r."Status" = 'live'
  );
$function$;

REVOKE ALL ON FUNCTION public.is_live_room_for_policy(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_live_room_for_policy(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.is_live_room_host_for_policy(p_room_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.live_audio_rooms r
    WHERE r."Id" = p_room_id
      AND r."HostCreatorId" = auth.uid()
  );
$function$;

REVOKE ALL ON FUNCTION public.is_live_room_host_for_policy(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_live_room_host_for_policy(uuid) TO authenticated;

DROP POLICY IF EXISTS members_select_public ON public.live_room_members;
CREATE POLICY members_select_room_context
ON public.live_room_members
FOR SELECT
TO authenticated
USING (
  "UserId" = (SELECT auth.uid())
  OR public.is_live_room_host_for_policy("RoomId")
  OR public.is_live_room_for_policy("RoomId")
);

DROP POLICY IF EXISTS presence_select_public ON public.live_room_presence;
CREATE POLICY presence_select_live_rooms
ON public.live_room_presence
FOR SELECT
TO authenticated
USING (public.is_live_room_for_policy("RoomId"));

DROP POLICY IF EXISTS speaker_requests_select_public ON public.live_speaker_requests;
CREATE POLICY speaker_requests_select_room_context
ON public.live_speaker_requests
FOR SELECT
TO authenticated
USING (
  user_id = (SELECT auth.uid())
  OR public.is_live_room_host_for_policy(room_id)
  OR public.is_live_room_for_policy(room_id)
);

DROP POLICY IF EXISTS "slots readable in room context" ON public.live_callin_slots;
CREATE POLICY slots_readable_in_live_rooms
ON public.live_callin_slots
FOR SELECT
TO public
USING (public.is_live_room_for_policy(room_id));

-- These tables are written by trusted RPCs / Edge Functions. No client code
-- uses direct analytics writes, and bans are host-managed authenticated data.
REVOKE ALL ON TABLE public.live_room_bans FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.live_room_analytics FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.live_room_analytics FROM PUBLIC, authenticated;
GRANT SELECT ON TABLE public.live_room_analytics TO authenticated;

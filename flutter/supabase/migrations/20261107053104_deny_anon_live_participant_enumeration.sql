-- Applied to production as 20261107053104.
-- Anonymous identities no longer enumerate participant, presence or requests.
-- Signed-in access remains unchanged pending room-scoped policy testing.
ALTER POLICY members_select_public ON public.live_room_members TO authenticated;
ALTER POLICY presence_select_public ON public.live_room_presence TO authenticated;
ALTER POLICY speaker_requests_select_public ON public.live_speaker_requests TO authenticated;
REVOKE SELECT ON public.live_room_members FROM anon;
REVOKE SELECT ON public.live_room_presence FROM anon;
REVOKE SELECT ON public.live_speaker_requests FROM anon;

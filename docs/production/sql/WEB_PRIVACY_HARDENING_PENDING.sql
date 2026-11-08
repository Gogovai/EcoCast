-- PROPOSED, NOT APPLIED — EcoCast web-first privacy cutover.
-- After web clients using get_my_profile_sensitive() are deployed,
-- create a versioned migration with the local Supabase CLI, run in staging,
-- and verify authenticated/anonymous PostgREST responses before production.
-- Do not run this file directly against production without that validation.
--
-- 1) Restrict sensitive profile columns at the privilege layer. RLS alone
-- cannot hide columns when an existing public SELECT policy uses true.
REVOKE SELECT, INSERT, UPDATE, DELETE ON public.profiles FROM anon, authenticated;
GRANT SELECT (id, display_name, username, bio, avatar_url, cover_url,
              website, country, created_at, updated_at)
ON public.profiles TO anon, authenticated;
GRANT INSERT (id, display_name, username, bio, avatar_url, cover_url,
              website, contact_email, country, date_of_birth)
ON public.profiles TO authenticated;
GRANT UPDATE (display_name, username, bio, avatar_url, cover_url,
              website, contact_email, country, date_of_birth)
ON public.profiles TO authenticated;
-- Age-verification flags must be managed exclusively by trusted backend code.
-- Service role retains table-wide access; this SQL deliberately does not
-- change the existing owner-scoped profile write RLS policies.

-- 2) Restrict anonymous access to sensitive live-room recording metadata.
REVOKE SELECT ON public.live_audio_rooms FROM anon;
GRANT SELECT ("Id", "HostCreatorId", "Title", "Description", "Category",
              "Language", "CoverImageUrl", "Status", "IsRecording",
              "ListenerCount", "ReactionCount", "GiftCount", "SpeakerCount",
              "StartedAt", "EndedAt", "CreatedAt", "PublicId", "IsLocked",
              "HostMicMuted", "SlowModeEnabled", "SlowModeSeconds",
              "FollowersOnly", "ChatMode", "GiftsEnabled",
              "StageRequestsEnabled", "MaxSpeakers", "is_explicit", "age_rating")
ON public.live_audio_rooms TO anon;
-- The authenticated role retains full live_audio_rooms SELECT in this phase
-- for backwards compatibility; a host-only metadata RPC is still needed.

-- 3) Restrict participant rosters and speaker requests to current members,
-- hosts, moderators and request owners, as appropriate.
CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC;
GRANT USAGE ON SCHEMA app_private TO authenticated;

CREATE OR REPLACE FUNCTION app_private.can_view_live_roster(p_room_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
 SELECT (SELECT auth.uid()) IS NOT NULL
  AND (
    EXISTS (SELECT 1 FROM public.live_audio_rooms r
            WHERE r."Id" = p_room_id AND r."HostCreatorId" = (SELECT auth.uid()))
    OR EXISTS (SELECT 1 FROM public.live_room_members m
               WHERE m."RoomId" = p_room_id AND m."UserId" = (SELECT auth.uid())
                 AND m."LeftAt" IS NULL)
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.can_moderate_speaker_requests(p_room_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
 SELECT (SELECT auth.uid()) IS NOT NULL
  AND (
    EXISTS (SELECT 1 FROM public.live_audio_rooms r
            WHERE r."Id" = p_room_id AND r."HostCreatorId" = (SELECT auth.uid()))
    OR EXISTS (SELECT 1 FROM public.live_room_members m
               WHERE m."RoomId" = p_room_id AND m."UserId" = (SELECT auth.uid())
                 AND m."LeftAt" IS NULL
                 AND m."Role" IN ('host', 'moderator', 'co-host'))
  );
$function$;

REVOKE ALL ON FUNCTION app_private.can_view_live_roster(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.can_moderate_speaker_requests(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.can_view_live_roster(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.can_moderate_speaker_requests(uuid) TO authenticated;

DROP POLICY IF EXISTS members_select_public ON public.live_room_members;
CREATE POLICY members_select_room_participants ON public.live_room_members
FOR SELECT TO authenticated
USING (app_private.can_view_live_roster("RoomId"));

DROP POLICY IF EXISTS presence_select_public ON public.live_room_presence;
CREATE POLICY presence_select_room_participants ON public.live_room_presence
FOR SELECT TO authenticated
USING (app_private.can_view_live_roster("RoomId"));

DROP POLICY IF EXISTS speaker_requests_select_public ON public.live_speaker_requests;
CREATE POLICY speaker_requests_select_authorized ON public.live_speaker_requests
FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid())
       OR app_private.can_moderate_speaker_requests(room_id));

-- 4) Deny untrusted scripture-cache writes; no room_id exists on this table.
DROP POLICY IF EXISTS "Hosts can insert scriptures" ON public.bible_scripture_cache;
REVOKE INSERT ON public.bible_scripture_cache FROM anon, authenticated;
-- Trusted backend caching may use service_role instead.

-- STAGING TESTS REQUIRED:
-- - anon profile safe fields = readable; contact_email/date_of_birth denied.
-- - authenticated user can read own private fields only via get_my_profile_sensitive.
-- - anon cannot list member/presence/speaker-request rows.
-- - current listener/host can see roster, nonmember cannot.
-- - requester/host/moderator sees speaker requests, unrelated user cannot.
-- - creator settings and account age gates render with the new RPC.
-- - anon live discovery still works without recording/background metadata.
-- - ensure profile onboarding upsert, owner edits, and account deletion still work.

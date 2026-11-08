-- Applied to production as 20261107053142.
-- Remove public access to recording internals while preserving room discovery.
REVOKE SELECT ON public.live_audio_rooms FROM anon;
GRANT SELECT ("Id", "HostCreatorId", "Title", "Description", "Category",
              "Language", "CoverImageUrl", "Status", "IsRecording",
              "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
              "SpeakerCount", "StartedAt", "EndedAt", "CreatedAt", "PublicId",
              "IsLocked", "HostMicMuted", "SlowModeEnabled", "SlowModeSeconds",
              "FollowersOnly", "ChatMode", "GiftsEnabled",
              "StageRequestsEnabled", "MaxSpeakers", "GreetingMessage",
              "is_explicit", "age_rating")
ON public.live_audio_rooms TO anon;

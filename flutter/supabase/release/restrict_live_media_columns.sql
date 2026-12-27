-- Apply only once production hosts can use my_live_room_media on web and Android 7.
-- Drop any earlier per-column grants as well as table-wide SELECT.
revoke select on public.live_audio_rooms from anon, authenticated, public;
do $$
declare cols text;
begin
  select string_agg(quote_ident(attname), ',') into cols
  from pg_attribute where attrelid='public.live_audio_rooms'::regclass and attnum>0 and not attisdropped;
  execute format('revoke select (%s) on public.live_audio_rooms from anon, authenticated, public',cols);
end $$;
grant select ("Id","PublicId","HostCreatorId","Title","Description","Category","Language",
"CoverImageUrl","Status","IsRecording","SaveAsPodcast","ListenerCount","ReactionCount",
"GiftCount","SpeakerCount","StartedAt","EndedAt","CreatedAt","UpdatedAt","IsLocked",
"HostMicMuted","SlowModeEnabled","SlowModeSeconds","FollowersOnly","PinnedMessageId",
"ChatMode","GiftsEnabled","StageRequestsEnabled","MaxSpeakers","GreetingMessage",
"is_explicit","age_rating","BackgroundAudioVolume","BackgroundAudioPlaying")
on public.live_audio_rooms to authenticated;
notify pgrst, 'reload schema';

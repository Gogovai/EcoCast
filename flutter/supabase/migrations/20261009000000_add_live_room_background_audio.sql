alter table public.live_audio_rooms
  add column if not exists "BackgroundAudioUrl" text,
  add column if not exists "BackgroundAudioVolume" real not null default 0.35,
  add column if not exists "BackgroundAudioPlaying" boolean not null default false;

alter table public.live_audio_rooms
  add constraint live_audio_rooms_background_audio_volume_range
  check ("BackgroundAudioVolume" >= 0 and "BackgroundAudioVolume" <= 1);

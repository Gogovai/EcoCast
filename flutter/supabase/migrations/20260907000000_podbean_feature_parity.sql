-- ═══════════════════════════════════════════════════════════════════
-- Podbean Feature Parity: folders, chapters, comments, ratings,
-- fan clubs, super chats, recording metadata, per-podcast settings
-- ═══════════════════════════════════════════════════════════════════

-- ── 1. Podcast Folders ─────────────────────────────────────────────
create table if not exists public.podcast_folders (
  id         bigserial primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  name       text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_podcast_folders_user on public.podcast_folders(user_id);

alter table public.podcast_folders enable row level security;

create policy "Users can manage own folders"
  on public.podcast_folders for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create table if not exists public.podcast_folder_items (
  id         bigserial primary key,
  folder_id  bigint not null references public.podcast_folders(id) on delete cascade,
  podcast_id bigint not null references public.podcasts(id) on delete cascade,
  added_at   timestamptz not null default now(),
  unique(folder_id, podcast_id)
);

create index if not exists idx_folder_items_folder on public.podcast_folder_items(folder_id);
create index if not exists idx_folder_items_podcast on public.podcast_folder_items(podcast_id);

alter table public.podcast_folder_items enable row level security;

create policy "Users can manage own folder items"
  on public.podcast_folder_items for all
  using (
    exists (
      select 1 from public.podcast_folders
      where id = folder_id and user_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.podcast_folders
      where id = folder_id and user_id = auth.uid()
    )
  );

-- ── 2. Episode Chapters ────────────────────────────────────────────
create table if not exists public.episode_chapters (
  id            bigserial primary key,
  episode_id    bigint not null references public.episodes(id) on delete cascade,
  title         text not null,
  start_seconds integer not null default 0,
  end_seconds   integer,
  created_at    timestamptz not null default now()
);

create index if not exists idx_chapters_episode on public.episode_chapters(episode_id);

alter table public.episode_chapters enable row level security;

create policy "Chapters are publicly readable"
  on public.episode_chapters for select
  using (true);

create policy "Creators can manage own episode chapters"
  on public.episode_chapters for all
  using (
    exists (
      select 1 from public.episodes e
      join public.podcasts p on p.id = e.podcast_id
      where e.id = episode_id and p.creator_user_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.episodes e
      join public.podcasts p on p.id = e.podcast_id
      where e.id = episode_id and p.creator_user_id = auth.uid()
    )
  );

-- ── 3. Podcast Comments ────────────────────────────────────────────
create table if not exists public.podcast_comments (
  id         bigserial primary key,
  podcast_id bigint not null references public.podcasts(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  text       text not null,
  parent_id  bigint references public.podcast_comments(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_comments_podcast on public.podcast_comments(podcast_id);
create index if not exists idx_comments_user on public.podcast_comments(user_id);
create index if not exists idx_comments_parent on public.podcast_comments(parent_id);

alter table public.podcast_comments enable row level security;

create policy "Comments are publicly readable"
  on public.podcast_comments for select
  using (true);

create policy "Authenticated users can create comments"
  on public.podcast_comments for insert
  with check (auth.uid() = user_id);

create policy "Users can update own comments"
  on public.podcast_comments for update
  using (auth.uid() = user_id);

create policy "Users can delete own comments"
  on public.podcast_comments for delete
  using (auth.uid() = user_id);

-- ── 4. Podcast Reviews / Ratings ───────────────────────────────────
create table if not exists public.podcast_reviews (
  id         bigserial primary key,
  podcast_id bigint not null references public.podcasts(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  rating     integer not null check (rating >= 1 and rating <= 5),
  review     text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(podcast_id, user_id)
);

create index if not exists idx_reviews_podcast on public.podcast_reviews(podcast_id);

alter table public.podcast_reviews enable row level security;

create policy "Reviews are publicly readable"
  on public.podcast_reviews for select
  using (true);

create policy "Authenticated users can create reviews"
  on public.podcast_reviews for insert
  with check (auth.uid() = user_id);

create policy "Users can update own reviews"
  on public.podcast_reviews for update
  using (auth.uid() = user_id);

create policy "Users can delete own reviews"
  on public.podcast_reviews for delete
  using (auth.uid() = user_id);

-- ── 5. Fan Clubs ───────────────────────────────────────────────────
create table if not exists public.fan_clubs (
  id         bigserial primary key,
  creator_id uuid not null references auth.users(id) on delete cascade,
  name       text not null,
  tiers      jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(creator_id)
);

alter table public.fan_clubs enable row level security;

create policy "Fan clubs are publicly readable"
  on public.fan_clubs for select
  using (true);

create policy "Creators can manage own fan club"
  on public.fan_clubs for all
  using (auth.uid() = creator_id)
  with check (auth.uid() = creator_id);

create table if not exists public.fan_club_members (
  id         bigserial primary key,
  club_id    bigint not null references public.fan_clubs(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  tier       text not null default 'free',
  joined_at  timestamptz not null default now(),
  unique(club_id, user_id)
);

create index if not exists idx_fan_members_club on public.fan_club_members(club_id);
create index if not exists idx_fan_members_user on public.fan_club_members(user_id);

alter table public.fan_club_members enable row level security;

create policy "Fan club members are publicly readable"
  on public.fan_club_members for select
  using (true);

create policy "Authenticated users can join fan clubs"
  on public.fan_club_members for insert
  with check (auth.uid() = user_id);

create policy "Users can leave fan clubs"
  on public.fan_club_members for delete
  using (auth.uid() = user_id);

-- ── 6. Super Chats ─────────────────────────────────────────────────
create table if not exists public.super_chats (
  id               bigserial primary key,
  room_id          bigint not null references public.live_audio_rooms("PublicId") on delete cascade,
  user_id          uuid not null references auth.users(id) on delete cascade,
  message          text not null,
  amount           integer not null default 0,
  duration_seconds integer not null default 30,
  created_at       timestamptz not null default now()
);

create index if not exists idx_super_chats_room on public.super_chats(room_id);

alter table public.super_chats enable row level security;

create policy "Super chats are readable in room context"
  on public.super_chats for select
  using (true);

create policy "Authenticated users can send super chats"
  on public.super_chats for insert
  with check (auth.uid() = user_id);

-- ── 7. Per-Podcast User Settings ───────────────────────────────────
create table if not exists public.podcast_user_settings (
  id              bigserial primary key,
  user_id         uuid not null references auth.users(id) on delete cascade,
  podcast_id      bigint not null references public.podcasts(id) on delete cascade,
  notifications   boolean not null default true,
  auto_download   boolean not null default false,
  playback_speed  double precision,
  skip_intro      integer default 0,
  skip_outro      integer default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique(user_id, podcast_id)
);

create index if not exists idx_podcast_settings_user on public.podcast_user_settings(user_id);

alter table public.podcast_user_settings enable row level security;

create policy "Users can manage own podcast settings"
  on public.podcast_user_settings for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ── 8. Recording Metadata ──────────────────────────────────────────
create table if not exists public.recordings (
  id             bigserial primary key,
  user_id        uuid not null references auth.users(id) on delete cascade,
  title          text not null,
  duration       integer not null default 0,
  file_url       text,
  status         text not null default 'draft',
  background_music boolean default false,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create index if not exists idx_recordings_user on public.recordings(user_id);

alter table public.recordings enable row level security;

create policy "Users can manage own recordings"
  on public.recordings for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

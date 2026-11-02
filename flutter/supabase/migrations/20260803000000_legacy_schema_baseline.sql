-- EcoCast legacy schema baseline
-- -----------------------------------------------------------------------------
-- The original EF-style schema was created manually before migration tracking
-- was enabled. A clean Supabase reset therefore had no tables for the first
-- versioned migrations to extend. This migration restores only that legacy
-- starting point; feature additions, policies, RPCs and seed content remain in
-- their existing ordered migrations below.
--
-- Definitions are intentionally limited to the pre-migration columns. They
-- mirror the legacy table shape consumed by the first seven migrations and
-- avoid importing the current production schema (which already contains later
-- feature columns and would mask migration-order defects).
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.users (
  id uuid PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS public.roles (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "Name" varchar(50) NOT NULL UNIQUE,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

INSERT INTO public.roles ("Name")
SELECT seed.role_name
FROM (VALUES ('Listener'), ('Creator')) AS seed(role_name)
WHERE NOT EXISTS (
  SELECT 1 FROM public.roles existing WHERE existing."Name" = seed.role_name
);

CREATE TABLE IF NOT EXISTS public.user_roles (
  "UserId" uuid NOT NULL,
  "RoleId" uuid NOT NULL REFERENCES public.roles ("Id") ON DELETE CASCADE,
  CONSTRAINT "PK_user_roles" PRIMARY KEY ("UserId", "RoleId"),
  CONSTRAINT "FK_user_roles_users_UserId"
    FOREIGN KEY ("UserId") REFERENCES public.users (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS public.podcasts (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "CreatorId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Title" varchar(120) NOT NULL,
  "Description" varchar(2000),
  "Category" varchar(100) NOT NULL,
  "Language" varchar(20) NOT NULL,
  "Country" varchar(100),
  "CoverImageUrl" varchar(2048),
  "BannerImageUrl" varchar(2048),
  "IsPublic" boolean NOT NULL DEFAULT true,
  "IsVerified" boolean NOT NULL DEFAULT false,
  "FollowersCount" integer NOT NULL DEFAULT 0,
  "EpisodeCount" integer NOT NULL DEFAULT 0,
  "TotalPlays" bigint NOT NULL DEFAULT 0,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.episodes (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "PodcastId" uuid REFERENCES public.podcasts ("Id") ON DELETE CASCADE,
  "Title" varchar(150) NOT NULL,
  "Description" varchar(3000),
  "EpisodeNumber" integer,
  "SeasonNumber" integer,
  "Duration" interval,
  "AudioUrl" varchar(2048),
  "ThumbnailUrl" varchar(2048),
  "PublishedAt" timestamptz,
  "Status" varchar(30) NOT NULL DEFAULT 'Draft',
  "PlayCount" bigint NOT NULL DEFAULT 0,
  "IsPublished" boolean NOT NULL DEFAULT false,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.live_audio_rooms (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "HostCreatorId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Title" varchar(140) NOT NULL,
  "Description" varchar(2000),
  "Category" varchar(100) NOT NULL,
  "Language" varchar(20) NOT NULL,
  "CoverImageUrl" varchar(2048),
  "Status" varchar(20) NOT NULL DEFAULT 'scheduled',
  "IsRecording" boolean NOT NULL DEFAULT false,
  "SaveAsPodcast" boolean NOT NULL DEFAULT false,
  "ListenerCount" integer NOT NULL DEFAULT 0,
  "ReactionCount" integer NOT NULL DEFAULT 0,
  "GiftCount" integer NOT NULL DEFAULT 0,
  "SpeakerCount" integer NOT NULL DEFAULT 0,
  "StartedAt" timestamptz,
  "EndedAt" timestamptz,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_room_members (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Role" varchar(20) NOT NULL,
  "JoinedAt" timestamptz NOT NULL DEFAULT now(),
  "LeftAt" timestamptz,
  "IsMuted" boolean NOT NULL DEFAULT false,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.live_room_messages (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Message" varchar(2000) NOT NULL,
  "MessageType" varchar(20) NOT NULL DEFAULT 'text',
  "DeletedAt" timestamptz,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.live_room_presence (
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Status" varchar(20) NOT NULL,
  "Role" varchar(20) NOT NULL,
  "JoinedAt" timestamptz NOT NULL DEFAULT now(),
  "LastSeen" timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT "PK_live_room_presence" PRIMARY KEY ("RoomId", "UserId")
);

CREATE TABLE IF NOT EXISTS public.live_room_reactions (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "ReactionType" varchar(40) NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_room_analytics (
  "RoomId" uuid PRIMARY KEY REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
  "PeakListeners" integer NOT NULL DEFAULT 0,
  "CurrentListeners" integer NOT NULL DEFAULT 0,
  "TotalReactions" integer NOT NULL DEFAULT 0,
  "TotalMessages" integer NOT NULL DEFAULT 0,
  "TotalShares" integer NOT NULL DEFAULT 0,
  "NewFollowers" integer NOT NULL DEFAULT 0,
  "AverageWatchTime" double precision NOT NULL DEFAULT 0,
  "RoomDuration" double precision NOT NULL DEFAULT 0,
  "EngagementScore" double precision NOT NULL DEFAULT 0,
  "UpdatedAt" timestamptz NOT NULL DEFAULT now()
);

-- Legacy creator-economy tables consumed by 20260804060000_connect_creator_economy.
CREATE TABLE IF NOT EXISTS public.coins (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "UserId" uuid NOT NULL UNIQUE,
  "Balance" integer NOT NULL DEFAULT 0,
  "TotalPurchased" integer NOT NULL DEFAULT 0,
  "TotalSpent" integer NOT NULL DEFAULT 0,
  "Currency" text NOT NULL DEFAULT 'USD',
  "LastUpdatedAt" timestamptz NOT NULL DEFAULT now(),
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.coin_packages (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "Name" varchar(120) NOT NULL,
  "Description" text,
  "CoinAmount" integer NOT NULL,
  "PriceAmount" numeric NOT NULL,
  "Currency" varchar(8) NOT NULL,
  "Status" varchar(30) NOT NULL,
  "SortOrder" integer NOT NULL DEFAULT 0,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.creator_wallets (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "CreatorId" uuid NOT NULL UNIQUE,
  "AvailableBalance" numeric NOT NULL DEFAULT 0,
  "PendingBalance" numeric NOT NULL DEFAULT 0,
  "LifetimeEarnings" numeric NOT NULL DEFAULT 0,
  "TodayEarnings" numeric NOT NULL DEFAULT 0,
  "WeeklyEarnings" numeric NOT NULL DEFAULT 0,
  "MonthlyEarnings" numeric NOT NULL DEFAULT 0,
  "TotalGifts" integer NOT NULL DEFAULT 0,
  "TopGift" text,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.gift_catalog (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "Name" varchar(120) NOT NULL,
  "Description" text NOT NULL,
  "Icon" text NOT NULL,
  "Animation" text NOT NULL,
  "CoinCost" integer NOT NULL,
  "Rarity" varchar(30) NOT NULL,
  "Category" varchar(50) NOT NULL,
  "Status" varchar(30) NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.gift_transactions (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "FromUserId" uuid NOT NULL,
  "CreatorId" uuid NOT NULL,
  "GiftId" uuid NOT NULL,
  "RoomId" uuid NOT NULL,
  "CoinCost" integer NOT NULL,
  "CreatorShare" numeric NOT NULL,
  "PlatformShare" numeric NOT NULL,
  "Status" text NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.wallet_transactions (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "WalletId" uuid NOT NULL,
  "ActorId" uuid NOT NULL,
  "TransactionType" text NOT NULL,
  "Amount" numeric NOT NULL,
  "Description" text NOT NULL,
  "Status" text NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.withdrawals (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "CreatorId" uuid NOT NULL,
  "WalletId" uuid NOT NULL,
  "Amount" numeric NOT NULL,
  "Status" text NOT NULL,
  "Note" text,
  "ReviewedAt" timestamptz,
  "ReviewNote" text,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE TABLE IF NOT EXISTS public.platform_revenue (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "TransactionId" uuid NOT NULL,
  "Amount" numeric NOT NULL,
  "SourceType" text NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz
);

CREATE INDEX IF NOT EXISTS idx_episodes_podcast_id
  ON public.episodes ("PodcastId");
CREATE INDEX IF NOT EXISTS idx_live_rooms_host
  ON public.live_audio_rooms ("HostCreatorId");
CREATE INDEX IF NOT EXISTS idx_live_members_room_user
  ON public.live_room_members ("RoomId", "UserId");

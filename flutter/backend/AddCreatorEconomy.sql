CREATE TABLE IF NOT EXISTS "__EFMigrationsHistory" (
    "MigrationId" character varying(150) NOT NULL,
    "ProductVersion" character varying(32) NOT NULL,
    CONSTRAINT "PK___EFMigrationsHistory" PRIMARY KEY ("MigrationId")
);

START TRANSACTION;
CREATE TABLE public.roles (
    "Id" uuid NOT NULL,
    "Name" character varying(50) NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_roles" PRIMARY KEY ("Id")
);

CREATE TABLE public.users (
    "Id" uuid NOT NULL,
    "Email" character varying(320) NOT NULL,
    "Username" character varying(50) NOT NULL,
    "PasswordHash" character varying(512) NOT NULL,
    "IsEmailVerified" boolean NOT NULL,
    "IsActive" boolean NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_users" PRIMARY KEY ("Id")
);

CREATE TABLE public.profiles (
    "Id" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "DisplayName" character varying(100) NOT NULL,
    "AvatarUrl" character varying(2048),
    "Bio" character varying(2000),
    "Country" character varying(100),
    "Website" character varying(2048),
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_profiles" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_profiles_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.refresh_tokens (
    "Id" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "Token" character varying(512) NOT NULL,
    "ExpiresAt" timestamp with time zone NOT NULL,
    "RevokedAt" timestamp with time zone,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_refresh_tokens" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_refresh_tokens_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.user_roles (
    "UserId" uuid NOT NULL,
    "RoleId" uuid NOT NULL,
    CONSTRAINT "PK_user_roles" PRIMARY KEY ("UserId", "RoleId"),
    CONSTRAINT "FK_user_roles_roles_RoleId" FOREIGN KEY ("RoleId") REFERENCES public.roles ("Id") ON DELETE CASCADE,
    CONSTRAINT "FK_user_roles_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

INSERT INTO public.roles ("Id", "CreatedAt", "Name", "UpdatedAt")
VALUES ('a7c1c5a1-8b77-4a06-8d19-9e780eeb0001', TIMESTAMPTZ '2026-01-01T00:00:00+00:00', 'Admin', NULL);
INSERT INTO public.roles ("Id", "CreatedAt", "Name", "UpdatedAt")
VALUES ('a7c1c5a1-8b77-4a06-8d19-9e780eeb0002', TIMESTAMPTZ '2026-01-01T00:00:00+00:00', 'Creator', NULL);
INSERT INTO public.roles ("Id", "CreatedAt", "Name", "UpdatedAt")
VALUES ('a7c1c5a1-8b77-4a06-8d19-9e780eeb0003', TIMESTAMPTZ '2026-01-01T00:00:00+00:00', 'Listener', NULL);
INSERT INTO public.roles ("Id", "CreatedAt", "Name", "UpdatedAt")
VALUES ('a7c1c5a1-8b77-4a06-8d19-9e780eeb0004', TIMESTAMPTZ '2026-01-01T00:00:00+00:00', 'Moderator', NULL);

CREATE UNIQUE INDEX "IX_profiles_UserId" ON public.profiles ("UserId");

CREATE UNIQUE INDEX "IX_refresh_tokens_Token" ON public.refresh_tokens ("Token");

CREATE INDEX "IX_refresh_tokens_UserId_ExpiresAt" ON public.refresh_tokens ("UserId", "ExpiresAt");

CREATE UNIQUE INDEX "IX_roles_Name" ON public.roles ("Name");

CREATE INDEX "IX_user_roles_RoleId" ON public.user_roles ("RoleId");

CREATE UNIQUE INDEX "IX_users_Email" ON public.users ("Email");

CREATE UNIQUE INDEX "IX_users_Username" ON public.users ("Username");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20260731131151_InitialIdentityMigration', '10.0.4');

COMMIT;

START TRANSACTION;
CREATE TABLE public.podcasts (
    "Id" uuid NOT NULL,
    "CreatorId" uuid NOT NULL,
    "Title" character varying(120) NOT NULL,
    "Description" character varying(2000),
    "Category" character varying(100) NOT NULL,
    "Language" character varying(20) NOT NULL,
    "Country" character varying(100),
    "CoverImageUrl" character varying(2048),
    "BannerImageUrl" character varying(2048),
    "IsPublic" boolean NOT NULL,
    "IsVerified" boolean NOT NULL,
    "FollowersCount" integer NOT NULL,
    "EpisodeCount" integer NOT NULL,
    "TotalPlays" bigint NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_podcasts" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_podcasts_users_CreatorId" FOREIGN KEY ("CreatorId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE INDEX "IX_podcasts_CreatorId" ON public.podcasts ("CreatorId");

CREATE INDEX "IX_podcasts_IsPublic_CreatedAt" ON public.podcasts ("IsPublic", "CreatedAt");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20260801054230_AddPodcastTable', '10.0.4');

COMMIT;

START TRANSACTION;
CREATE TABLE public.episodes (
    "Id" uuid NOT NULL,
    "PodcastId" uuid NOT NULL,
    "Title" character varying(150) NOT NULL,
    "Description" character varying(3000),
    "EpisodeNumber" integer NOT NULL,
    "SeasonNumber" integer NOT NULL,
    "Duration" interval NOT NULL,
    "AudioUrl" character varying(2048) NOT NULL,
    "ThumbnailUrl" character varying(2048),
    "PublishedAt" timestamp with time zone,
    "Status" character varying(30) NOT NULL,
    "PlayCount" bigint NOT NULL,
    "IsPublished" boolean NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_episodes" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_episodes_podcasts_PodcastId" FOREIGN KEY ("PodcastId") REFERENCES public.podcasts ("Id") ON DELETE CASCADE
);

CREATE INDEX "IX_episodes_IsPublished_PublishedAt" ON public.episodes ("IsPublished", "PublishedAt");

CREATE INDEX "IX_episodes_PodcastId" ON public.episodes ("PodcastId");

CREATE UNIQUE INDEX "IX_episodes_PodcastId_SeasonNumber_EpisodeNumber" ON public.episodes ("PodcastId", "SeasonNumber", "EpisodeNumber");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20260801060520_AddEpisodeTable', '10.0.4');

COMMIT;

START TRANSACTION;
CREATE TABLE public.coin_packages (
    "Id" uuid NOT NULL,
    "Name" character varying(120) NOT NULL,
    "Description" text,
    "CoinAmount" integer NOT NULL,
    "PriceAmount" numeric NOT NULL,
    "Currency" character varying(8) NOT NULL,
    "Status" character varying(30) NOT NULL,
    "SortOrder" integer NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_coin_packages" PRIMARY KEY ("Id")
);

CREATE TABLE public.coins (
    "Id" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "Balance" integer NOT NULL,
    "TotalPurchased" integer NOT NULL,
    "TotalSpent" integer NOT NULL,
    "Currency" text NOT NULL,
    "LastUpdatedAt" timestamp with time zone NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_coins" PRIMARY KEY ("Id")
);

CREATE TABLE public.creator_wallets (
    "Id" uuid NOT NULL,
    "CreatorId" uuid NOT NULL,
    "AvailableBalance" numeric NOT NULL,
    "PendingBalance" numeric NOT NULL,
    "LifetimeEarnings" numeric NOT NULL,
    "TodayEarnings" numeric NOT NULL,
    "WeeklyEarnings" numeric NOT NULL,
    "MonthlyEarnings" numeric NOT NULL,
    "TotalGifts" integer NOT NULL,
    "TopGift" text,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_creator_wallets" PRIMARY KEY ("Id")
);

CREATE TABLE public.gift_catalog (
    "Id" uuid NOT NULL,
    "Name" character varying(120) NOT NULL,
    "Description" text NOT NULL,
    "Icon" text NOT NULL,
    "Animation" text NOT NULL,
    "CoinCost" integer NOT NULL,
    "Rarity" character varying(30) NOT NULL,
    "Category" character varying(50) NOT NULL,
    "Status" character varying(30) NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_gift_catalog" PRIMARY KEY ("Id")
);

CREATE TABLE public.gift_transactions (
    "Id" uuid NOT NULL,
    "FromUserId" uuid NOT NULL,
    "CreatorId" uuid NOT NULL,
    "GiftId" uuid NOT NULL,
    "RoomId" uuid NOT NULL,
    "CoinCost" integer NOT NULL,
    "CreatorShare" numeric NOT NULL,
    "PlatformShare" numeric NOT NULL,
    "Status" text NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_gift_transactions" PRIMARY KEY ("Id")
);

CREATE TABLE public.live_audio_rooms (
    "Id" uuid NOT NULL,
    "HostCreatorId" uuid NOT NULL,
    "Title" character varying(140) NOT NULL,
    "Description" character varying(2000),
    "Category" character varying(100) NOT NULL,
    "Language" character varying(20) NOT NULL,
    "CoverImageUrl" character varying(2048),
    "Status" character varying(20) NOT NULL,
    "IsRecording" boolean NOT NULL,
    "SaveAsPodcast" boolean NOT NULL,
    "ListenerCount" integer NOT NULL,
    "ReactionCount" integer NOT NULL,
    "GiftCount" integer NOT NULL,
    "SpeakerCount" integer NOT NULL,
    "StartedAt" timestamp with time zone,
    "EndedAt" timestamp with time zone,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_live_audio_rooms" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_live_audio_rooms_users_HostCreatorId" FOREIGN KEY ("HostCreatorId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.platform_revenue (
    "Id" uuid NOT NULL,
    "TransactionId" uuid NOT NULL,
    "Amount" numeric NOT NULL,
    "SourceType" text NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_platform_revenue" PRIMARY KEY ("Id")
);

CREATE TABLE public.wallet_transactions (
    "Id" uuid NOT NULL,
    "WalletId" uuid NOT NULL,
    "ActorId" uuid NOT NULL,
    "TransactionType" text NOT NULL,
    "Amount" numeric NOT NULL,
    "Description" text NOT NULL,
    "Status" text NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_wallet_transactions" PRIMARY KEY ("Id")
);

CREATE TABLE public.withdrawals (
    "Id" uuid NOT NULL,
    "CreatorId" uuid NOT NULL,
    "WalletId" uuid NOT NULL,
    "Amount" numeric NOT NULL,
    "Status" text NOT NULL,
    "Note" text,
    "ReviewedAt" timestamp with time zone,
    "ReviewNote" text,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_withdrawals" PRIMARY KEY ("Id")
);

CREATE TABLE public.live_room_analytics (
    "RoomId" uuid NOT NULL,
    "PeakListeners" integer NOT NULL,
    "CurrentListeners" integer NOT NULL,
    "TotalReactions" integer NOT NULL,
    "TotalMessages" integer NOT NULL,
    "TotalShares" integer NOT NULL,
    "NewFollowers" integer NOT NULL,
    "AverageWatchTime" double precision NOT NULL,
    "RoomDuration" double precision NOT NULL,
    "EngagementScore" double precision NOT NULL,
    "UpdatedAt" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_live_room_analytics" PRIMARY KEY ("RoomId"),
    CONSTRAINT "FK_live_room_analytics_live_audio_rooms_RoomId" FOREIGN KEY ("RoomId") REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE
);

CREATE TABLE public.live_room_members (
    "Id" uuid NOT NULL,
    "RoomId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "Role" character varying(20) NOT NULL,
    "JoinedAt" timestamp with time zone NOT NULL,
    "LeftAt" timestamp with time zone,
    "IsMuted" boolean NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_live_room_members" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_live_room_members_live_audio_rooms_RoomId" FOREIGN KEY ("RoomId") REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
    CONSTRAINT "FK_live_room_members_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.live_room_messages (
    "Id" uuid NOT NULL,
    "RoomId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "Message" character varying(2000) NOT NULL,
    "MessageType" character varying(20) NOT NULL,
    "DeletedAt" timestamp with time zone,
    "CreatedAt" timestamp with time zone NOT NULL,
    "UpdatedAt" timestamp with time zone,
    CONSTRAINT "PK_live_room_messages" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_live_room_messages_live_audio_rooms_RoomId" FOREIGN KEY ("RoomId") REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
    CONSTRAINT "FK_live_room_messages_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.live_room_presence (
    "RoomId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "Status" character varying(20) NOT NULL,
    "Role" character varying(20) NOT NULL,
    "JoinedAt" timestamp with time zone NOT NULL,
    "LastSeen" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_live_room_presence" PRIMARY KEY ("RoomId", "UserId"),
    CONSTRAINT "FK_live_room_presence_live_audio_rooms_RoomId" FOREIGN KEY ("RoomId") REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
    CONSTRAINT "FK_live_room_presence_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE TABLE public.live_room_reactions (
    "Id" uuid NOT NULL,
    "RoomId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "ReactionType" character varying(40) NOT NULL,
    "CreatedAt" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_live_room_reactions" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_live_room_reactions_live_audio_rooms_RoomId" FOREIGN KEY ("RoomId") REFERENCES public.live_audio_rooms ("Id") ON DELETE CASCADE,
    CONSTRAINT "FK_live_room_reactions_users_UserId" FOREIGN KEY ("UserId") REFERENCES public.users ("Id") ON DELETE CASCADE
);

CREATE INDEX "IX_coin_packages_Status" ON public.coin_packages ("Status");

CREATE UNIQUE INDEX "IX_coins_UserId" ON public.coins ("UserId");

CREATE UNIQUE INDEX "IX_creator_wallets_CreatorId" ON public.creator_wallets ("CreatorId");

CREATE INDEX "IX_gift_catalog_Status_Category" ON public.gift_catalog ("Status", "Category");

CREATE INDEX "IX_gift_transactions_CreatorId" ON public.gift_transactions ("CreatorId");

CREATE INDEX "IX_gift_transactions_RoomId" ON public.gift_transactions ("RoomId");

CREATE INDEX "IX_gift_transactions_Status" ON public.gift_transactions ("Status");

CREATE INDEX "IX_live_audio_rooms_CreatedAt" ON public.live_audio_rooms ("CreatedAt");

CREATE INDEX "IX_live_audio_rooms_HostCreatorId" ON public.live_audio_rooms ("HostCreatorId");

CREATE INDEX "IX_live_audio_rooms_Status" ON public.live_audio_rooms ("Status");

CREATE INDEX "IX_live_room_members_RoomId" ON public.live_room_members ("RoomId");

CREATE INDEX "IX_live_room_members_RoomId_UserId_LeftAt" ON public.live_room_members ("RoomId", "UserId", "LeftAt");

CREATE INDEX "IX_live_room_members_UserId" ON public.live_room_members ("UserId");

CREATE INDEX "IX_live_room_messages_CreatedAt" ON public.live_room_messages ("CreatedAt");

CREATE INDEX "IX_live_room_messages_RoomId" ON public.live_room_messages ("RoomId");

CREATE INDEX "IX_live_room_messages_UserId" ON public.live_room_messages ("UserId");

CREATE INDEX "IX_live_room_presence_LastSeen" ON public.live_room_presence ("LastSeen");

CREATE INDEX "IX_live_room_presence_RoomId" ON public.live_room_presence ("RoomId");

CREATE INDEX "IX_live_room_presence_UserId" ON public.live_room_presence ("UserId");

CREATE INDEX "IX_live_room_reactions_CreatedAt" ON public.live_room_reactions ("CreatedAt");

CREATE INDEX "IX_live_room_reactions_RoomId" ON public.live_room_reactions ("RoomId");

CREATE INDEX "IX_live_room_reactions_UserId" ON public.live_room_reactions ("UserId");

CREATE UNIQUE INDEX "IX_platform_revenue_TransactionId" ON public.platform_revenue ("TransactionId");

CREATE INDEX "IX_wallet_transactions_TransactionType" ON public.wallet_transactions ("TransactionType");

CREATE INDEX "IX_wallet_transactions_WalletId" ON public.wallet_transactions ("WalletId");

CREATE INDEX "IX_withdrawals_CreatorId" ON public.withdrawals ("CreatorId");

CREATE INDEX "IX_withdrawals_Status" ON public.withdrawals ("Status");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20260801175919_AddCreatorEconomy', '10.0.4');

COMMIT;


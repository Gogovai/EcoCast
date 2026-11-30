-- Membership changes and paid chat writes go through the accounting RPCs.
DROP POLICY IF EXISTS "Members manage own" ON public.fan_club_members;
CREATE POLICY "Members read own memberships" ON public.fan_club_members FOR SELECT TO authenticated USING (auth.uid() = user_id);
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.fan_club_members FROM PUBLIC, anon, authenticated;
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


DROP POLICY IF EXISTS "Authenticated users can send super chats" ON public.super_chats;
DROP POLICY IF EXISTS "Super chats are readable in room context" ON public.super_chats;
REVOKE ALL ON public.super_chats FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.super_chats TO authenticated;
CREATE POLICY super_chat_room_read ON public.super_chats FOR SELECT TO authenticated USING (
 EXISTS (SELECT 1 FROM public.live_audio_rooms r WHERE r."PublicId" = super_chats.room_id
 AND (r."HostCreatorId" = auth.uid() OR EXISTS (SELECT 1 FROM public.live_room_members m
 WHERE m."RoomId" = r."Id" AND m."UserId" = auth.uid() AND m."LeftAt" IS NULL)))
);
CREATE INDEX IF NOT EXISTS idx_super_chat_sender_time ON public.super_chats(user_id, created_at);

CREATE OR REPLACE FUNCTION public.live_chat_denial(v_room public.live_audio_rooms, v_uid uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, public AS $$
DECLARE
  p_room_id uuid := v_room."Id";
  v_member public.live_room_members%ROWTYPE;
  v_ban_reason text;
  v_last_sent timestamptz;
BEGIN
  IF v_room."Status" IS DISTINCT FROM 'live' THEN
    RETURN jsonb_build_object('ok',false,'reason','not_live');
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_room_id::text || ':' || v_uid::text, 0));
  -- Sender must be an active member of the room.
  SELECT * INTO v_member
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Bans: a mute (reason 'muted') is NOT a ban — distinct reason returned.
  SELECT reason INTO v_ban_reason
  FROM public.live_room_bans
  WHERE room_id = p_room_id AND user_id = v_uid
  LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', false,
      'reason',
      CASE WHEN v_ban_reason = 'muted' THEN 'muted' ELSE 'banned' END
    );
  END IF;

  -- Slow mode never applies to host / co-host / speaker / moderator.
  IF v_member."Role" = 'listener' AND (v_room."SlowModeEnabled" OR v_room."ChatMode" = 'slow') THEN
    SELECT "CreatedAt" INTO v_last_sent
    FROM public.live_room_messages
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "DeletedAt" IS NULL
    ORDER BY "CreatedAt" DESC
    LIMIT 1;
    SELECT greatest(v_last_sent, max(created_at)) INTO v_last_sent
    FROM public.super_chats WHERE room_id = v_room."PublicId" AND user_id = v_uid;
    IF v_last_sent IS NOT NULL AND
       now() - v_last_sent < make_interval(secs => coalesce(v_room."SlowModeSeconds", 10)) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'slow_mode');
    END IF;
  END IF;

  -- Chat muted by the host: listeners and speakers are silenced, staff
  -- (host / co-host / moderator) can still post.
  IF v_room."ChatMode" = 'muted'
     AND v_member."Role" IN ('listener', 'speaker') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'chat_muted');
  END IF;

  -- Followers-only: listeners must follow the host creator.
  IF v_member."Role" = 'listener' AND (v_room."FollowersOnly" OR v_room."ChatMode" = 'followersOnly') THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  IF v_member."Role" = 'listener' AND v_room."ChatMode" = 'subscribersOnly' AND NOT EXISTS (
    SELECT 1 FROM public.fan_club_members m JOIN public.fan_club_tiers t ON t.id = m.tier_id
    WHERE t.creator_id = v_room."HostCreatorId" AND m.user_id = v_uid AND m.status = 'active'
      AND (m.expires_at IS NULL OR m.expires_at > now())
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'subscribers_only');
  END IF;
  RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.live_chat_denial(public.live_audio_rooms,uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.join_fan_club(p_tier_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_tier public.fan_club_tiers%ROWTYPE;
  v_price integer;
  v_existing public.fan_club_members%ROWTYPE;
  v_creator_share numeric;
  v_platform_share numeric;
  v_creator_wallet_id uuid;
  v_txn_id uuid := gen_random_uuid();
  v_expires timestamptz;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO v_tier FROM public.fan_club_tiers WHERE id = p_tier_id;
  IF v_tier.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'tier_missing');
  END IF;
  IF NOT v_tier.is_active THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'tier_inactive');
  END IF;
  IF v_tier.creator_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_join_own');
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text || ':' || p_tier_id::text, 0));
  -- Already an active member → treat as success (idempotent join).
  SELECT * INTO v_existing FROM public.fan_club_members
  WHERE user_id = v_uid AND tier_id = p_tier_id;
  IF v_existing.status = 'active' AND
     (v_existing.expires_at IS NULL OR v_existing.expires_at > now()) THEN
    RETURN jsonb_build_object('ok', true, 'already_member', true);
  END IF;

  v_price := v_tier.price_coins_monthly;
  IF v_price IS NULL OR v_price < 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_price');
  END IF;
  v_expires := now() + interval '30 days';

  -- Atomic guarded debit — the UPDATE only succeeds when the balance
  -- covers the price, so two concurrent joins cannot overdraw.
  IF v_price > 0 THEN
    PERFORM public.ensure_wallet();
    UPDATE public.coins
    SET "Balance" = "Balance" - v_price,
        "TotalSpent" = "TotalSpent" + v_price,
        "LastUpdatedAt" = now(),
        "UpdatedAt" = now()
    WHERE "UserId" = v_uid AND "Balance" >= v_price;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
    END IF;
  END IF;

  INSERT INTO public.fan_club_members (user_id, tier_id, status, joined_at, expires_at)
  VALUES (v_uid, p_tier_id, 'active', now(), v_expires)
  ON CONFLICT (user_id, tier_id) DO UPDATE
    SET status = 'active',
        joined_at = now(),
        expires_at = v_expires,
        cancelled_at = NULL;

  UPDATE public.fan_club_tiers
  SET member_count = member_count + 1, updated_at = now()
  WHERE id = p_tier_id AND v_existing.status IS DISTINCT FROM 'active';

  IF v_price > 0 THEN
    -- 70/30 of the full coin value (matches the gift split).
    v_creator_share := round(v_price * 0.70, 2);
    v_platform_share := round(v_price * 0.30, 2);

    SELECT "Id" INTO v_creator_wallet_id
    FROM public.creator_wallets WHERE "CreatorId" = v_tier.creator_id;
    IF v_creator_wallet_id IS NULL THEN
      INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                          "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                          "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
      VALUES (gen_random_uuid(), v_tier.creator_id, 0, 0, 0, 0, 0, 0, 0, now(), now())
      ON CONFLICT ("CreatorId") DO UPDATE SET "CreatorId" = EXCLUDED."CreatorId"
      RETURNING "Id" INTO v_creator_wallet_id;
    END IF;

    UPDATE public.creator_wallets
    SET "AvailableBalance" = "AvailableBalance" + v_creator_share,
        "LifetimeEarnings" = "LifetimeEarnings" + v_creator_share,
        "TodayEarnings" = "TodayEarnings" + v_creator_share,
        "WeeklyEarnings" = "WeeklyEarnings" + v_creator_share,
        "MonthlyEarnings" = "MonthlyEarnings" + v_creator_share,
        "UpdatedAt" = now()
    WHERE "CreatorId" = v_tier.creator_id;

    INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                            "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
    VALUES (v_txn_id, v_creator_wallet_id, v_uid, 'gift', v_creator_share,
            'Fan Club: ' || v_tier.name, 'completed', now(), now());

    INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), v_txn_id, v_platform_share, 'fan_club', now(), now());
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'expires_at', v_expires,
    'remaining_balance', (SELECT "Balance" FROM public.coins WHERE "UserId" = v_uid)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_fan_club_membership(p_membership_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_member public.fan_club_members%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO v_member FROM public.fan_club_members WHERE id = p_membership_id;
  IF v_member.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'membership_missing');
  END IF;
  -- Only the member themselves (or the tier owner) may cancel.
  IF v_member.user_id <> v_uid
     AND NOT EXISTS (
       SELECT 1 FROM public.fan_club_tiers
       WHERE id = v_member.tier_id AND creator_id = v_uid
     ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_allowed');
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_member.user_id::text || ':' || v_member.tier_id::text, 0));
  SELECT * INTO STRICT v_member FROM public.fan_club_members WHERE id = p_membership_id;
  IF v_member.status <> 'active' THEN
    RETURN jsonb_build_object('ok', true, 'already_cancelled', true);
  END IF;

  UPDATE public.fan_club_members
  SET status = 'cancelled', cancelled_at = now()
  WHERE id = p_membership_id;

  UPDATE public.fan_club_tiers
  SET member_count = GREATEST(0, member_count - 1), updated_at = now()
  WHERE id = v_member.tier_id;

  RETURN jsonb_build_object('ok', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.send_live_message(p_room_id uuid, p_message text, p_message_type text DEFAULT 'chat'::text, p_reply_to_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_denial jsonb;
  v_uid uuid;
  v_room public.live_audio_rooms%ROWTYPE;
  v_reply_user_id uuid;
  v_trimmed text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  IF p_message_type IS DISTINCT FROM 'chat' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_message_type');
  END IF;
  v_trimmed := trim(p_message);
  IF length(v_trimmed) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long', 'max_length', 2000);
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;
  IF v_room."Status" != 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  v_denial := public.live_chat_denial(v_room, v_uid);
  IF v_denial IS NOT NULL THEN RETURN v_denial; END IF;

  -- Reply target must exist in the same room.
  IF p_reply_to_id IS NOT NULL THEN
    SELECT "UserId" INTO v_reply_user_id
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id AND "RoomId" = p_room_id;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  INSERT INTO public.live_room_messages (
    "Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt"
  ) VALUES (
    gen_random_uuid(), p_room_id, v_uid, v_trimmed, p_message_type,
    p_reply_to_id, now(), now()
  );

  UPDATE public.live_room_analytics
  SET "TotalMessages" = "TotalMessages" + 1, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.send_super_chat(p_room_id bigint, p_message text, p_amount integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_denial jsonb;
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_creator_share numeric;
  v_platform_share numeric;
  v_creator_wallet_id uuid;
  v_txn_id uuid;
  v_duration integer;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  IF p_message IS NULL OR btrim(p_message) = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  IF p_amount IS NULL OR p_amount < 1 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  IF length(btrim(p_message)) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long');
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('super-chat:' || v_uid::text, 0));
  -- Spam prevention: cap super chats per user (20/min).
  IF (SELECT count(*) FROM public.super_chats
      WHERE user_id = v_uid AND created_at >= now() - interval '1 minute') >= 20 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'rate_limit');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "PublicId" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_missing');
  END IF;

  v_denial := public.live_chat_denial(v_room, v_uid);
  IF v_denial IS NOT NULL THEN RETURN v_denial; END IF;

  -- Pinned duration scales with the amount (matches the client tiers).
  v_duration := CASE
    WHEN p_amount >= 500 THEN 300
    WHEN p_amount >= 200 THEN 120
    WHEN p_amount >= 100 THEN 60
    ELSE 30
  END;

  -- Atomic debit — the guarded UPDATE refuses when the balance is short.
  PERFORM public.ensure_wallet();
  UPDATE public.coins
  SET "Balance" = "Balance" - p_amount,
      "TotalSpent" = "TotalSpent" + p_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_uid AND "Balance" >= p_amount;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
  END IF;

  -- `super_chats.id` is bigserial, so the row id cannot double as the
  -- platform-revenue transaction id (a uuid). Mint one instead.
  v_txn_id := gen_random_uuid();
  INSERT INTO public.super_chats (room_id, user_id, message, amount, duration_seconds)
  VALUES (p_room_id, v_uid, btrim(p_message), p_amount, v_duration);

  v_creator_share := round(p_amount * 0.70, 2);
  v_platform_share := round(p_amount * 0.30, 2);

  SELECT "Id" INTO v_creator_wallet_id FROM public.creator_wallets WHERE "CreatorId" = v_room."HostCreatorId";
  IF v_creator_wallet_id IS NULL THEN
    INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                        "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                        "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), v_room."HostCreatorId", 0, 0, 0, 0, 0, 0, 0, now(), now())
    ON CONFLICT ("CreatorId") DO UPDATE SET "CreatorId" = EXCLUDED."CreatorId"
    RETURNING "Id" INTO v_creator_wallet_id;
  END IF;

  UPDATE public.creator_wallets
  SET "AvailableBalance" = "AvailableBalance" + v_creator_share,
      "LifetimeEarnings" = "LifetimeEarnings" + v_creator_share,
      "TodayEarnings" = "TodayEarnings" + v_creator_share,
      "WeeklyEarnings" = "WeeklyEarnings" + v_creator_share,
      "MonthlyEarnings" = "MonthlyEarnings" + v_creator_share,
      "UpdatedAt" = now()
  WHERE "Id" = v_creator_wallet_id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (v_txn_id, v_creator_wallet_id, v_uid, 'super_chat', v_creator_share,
          'Super chat', 'completed', now(), now());

  INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_txn_id, v_platform_share, 'super_chat', now(), now());

  RETURN jsonb_build_object(
    'ok', true,
    'remaining_balance', (SELECT "Balance" FROM public.coins WHERE "UserId" = v_uid),
    'duration_seconds', v_duration,
    'creator_share', v_creator_share
  );
END;
$function$;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.live_room_reactions FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.send_live_reaction(p_room_id uuid, p_reaction_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "Status" = 'live') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  IF p_reaction_type IS NULL OR length(p_reaction_type) NOT BETWEEN 1 AND 32 THEN
    RAISE EXCEPTION 'Invalid reaction' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.live_room_members WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL)
    AND NOT EXISTS (SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid) THEN
    RAISE EXCEPTION 'Join the room before reacting' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
    RAISE EXCEPTION 'Reactions are unavailable for this participant' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.live_room_reactions ("Id", "RoomId", "UserId", "ReactionType", "CreatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, p_reaction_type, now());

  UPDATE public.live_audio_rooms
  SET "ReactionCount" = "ReactionCount" + 1, "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "TotalReactions")
  VALUES (p_room_id, 1)
  ON CONFLICT ("RoomId") DO UPDATE SET
    "TotalReactions" = live_room_analytics."TotalReactions" + 1,
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true);
END;
$function$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname='supabase_realtime')
    AND NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='super_chats') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.super_chats;
  END IF;
END;
$$;

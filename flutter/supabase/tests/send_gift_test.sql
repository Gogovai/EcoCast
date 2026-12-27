-- ═════════════════════════════════════════════════════════════════════
-- send_gift — SQL-level integration tests (pgTAP)
--
-- Exercises the FINAL authoritative `send_gift` definition against a real
-- Postgres (run via `supabase db test --linked` or `--local`):
--   • 70/30 split of the full coin cost
--   • full-value conservation (creator + platform == cost, incl. rounding)
--   • insufficient-balance rejection
--   • atomic guarded debit (no overdraft / no check-then-act)
--   • GiftsEnabled (gifts_disabled) rejection
--   • 40-gifts-per-minute rate limit
--   • successful ledger writes (coins, gift_transactions,
--     creator_wallets, wallet_transactions, platform_revenue,
--     live_audio_rooms.GiftCount)
--
-- Everything runs inside BEGIN/ROLLBACK so no fixture data or ledger
-- writes persist on the database under test.
-- ═════════════════════════════════════════════════════════════════════

BEGIN;

-- ── Fixtures ──────────────────────────────────────────────────────────
-- Fixed UUIDs so assertions are deterministic.
DO $$
BEGIN
  -- Auth identities first (public.users has an FK back to auth.users).
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
          'pgtap-sender@test.local', 'x', now(), '{"full_name":"pgTAP Sender"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
          'pgtap-creator@test.local', 'x', now(), '{"full_name":"pgTAP Creator"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
          'pgtap-rate@test.local', 'x', now(), '{"full_name":"pgTAP Rate"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Sender (authenticated gifter).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', 'pgtap-sender@test.local', 'pgtap_sender', 'pgTAP Sender', 'listener', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Creator (room host / gift recipient).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000002', 'pgtap-creator@test.local', 'pgtap_creator', 'pgTAP Creator', 'creator', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Dedicated sender for the rate-limit test (isolated ledger).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000003', 'pgtap-rate@test.local', 'pgtap_rate', 'pgTAP Rate', 'listener', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Sender coin wallets.
  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased", "TotalSpent",
                            "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000001', 500, 0, 500, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;

  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased", "TotalSpent",
                            "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000003', 1000, 0, 1000, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;

  -- Gifts in the catalog (Status = 'active').
  INSERT INTO public.gift_catalog ("Id", "Name", "Description", "Icon", "Animation", "CoinCost",
                                   "Rarity", "Category", "Status", "CreatedAt", "UpdatedAt")
  VALUES ('cccc0000-0000-0000-0000-000000000001', 'Test Diamond', 'pgTAP fixture', 'diamond_rounded', 'sparkle', 100, 'legendary', 'premium', 'active', now(), now()),
         ('cccc0000-0000-0000-0000-000000000002', 'Test Seven',   'pgTAP fixture', 'star_rounded', 'none', 7, 'common', 'popular', 'active', now(), now()),
         ('cccc0000-0000-0000-0000-000000000003', 'Test Five',    'pgTAP fixture', 'cake_rounded', 'none', 5, 'common', 'food', 'active', now(), now()),
         ('cccc0000-0000-0000-0000-000000000004', 'Test Inactive', 'pgTAP fixture', 'paw_rounded', 'none', 10, 'common', 'animals', 'inactive', now(), now())
  ON CONFLICT ("Id") DO NOTHING;

  -- Rooms (gifts enabled + one with gifts disabled).
  INSERT INTO public.live_audio_rooms ("Id", "HostCreatorId", "Title", "Category", "Language",
      "Status", "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
      "SpeakerCount", "CreatedAt", "IsLocked", "HostMicMuted", "SlowModeEnabled",
      "SlowModeSeconds", "FollowersOnly", "ChatMode", "LastHeartbeatAt", "GiftsEnabled",
      "StageRequestsEnabled", "MaxSpeakers")
  VALUES ('bbbb0000-0000-0000-0000-000000000001', 'aaaa0000-0000-0000-0000-000000000002',
          'pgTAP Room', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
          now(), false, false, false, 0, false, 'normal', now(), true, false, 5)
  ON CONFLICT ("Id") DO NOTHING;

  INSERT INTO public.live_audio_rooms ("Id", "HostCreatorId", "Title", "Category", "Language",
      "Status", "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
      "SpeakerCount", "CreatedAt", "IsLocked", "HostMicMuted", "SlowModeEnabled",
      "SlowModeSeconds", "FollowersOnly", "ChatMode", "LastHeartbeatAt", "GiftsEnabled",
      "StageRequestsEnabled", "MaxSpeakers")
  VALUES ('bbbb0000-0000-0000-0000-000000000002', 'aaaa0000-0000-0000-0000-000000000002',
          'pgTAP No-Gift Room', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
          now(), false, false, false, 0, false, 'normal', now(), false, false, 5)
  ON CONFLICT ("Id") DO NOTHING;
END $$;

-- Impersonate the sender for the SECURITY DEFINER function (auth.uid()).
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);

SELECT plan(26);

-- 1. Successful send returns ok=true with creator_share.
SELECT ok(
  (public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                    'cccc0000-0000-0000-0000-000000000001'::uuid, 1) ->> 'ok')::boolean,
  'send_gift succeeds for a 100-coin gift'
);

-- 2. 70/30 split recorded on gift_transactions.
SELECT is(
  (SELECT "CreatorShare"  FROM public.gift_transactions WHERE "FromUserId" = 'aaaa0000-0000-0000-0000-000000000001' ORDER BY "CreatedAt" DESC LIMIT 1),
  70.00,
  'creator share is 70% of the 100-coin cost'
);
SELECT is(
  (SELECT "PlatformShare" FROM public.gift_transactions WHERE "FromUserId" = 'aaaa0000-0000-0000-0000-000000000001' ORDER BY "CreatedAt" DESC LIMIT 1),
  30.00,
  'platform share is 30% of the 100-coin cost'
);

-- 3. Full-value conservation: creator + platform == full coin cost.
SELECT is(
  (SELECT "CreatorShare" + "PlatformShare" FROM public.gift_transactions WHERE "FromUserId" = 'aaaa0000-0000-0000-0000-000000000001' ORDER BY "CreatedAt" DESC LIMIT 1),
  100.00,
  'creator + platform == full 100-coin cost (no vanishing value)'
);

-- 4. Buyer wallet debited in full.
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  400,
  'sender balance is 500 - 100 = 400'
);
SELECT is(
  (SELECT "TotalSpent" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  100,
  'sender TotalSpent incremented by the full cost'
);

-- 5. Creator wallet credited 70.
SELECT is(
  (SELECT "AvailableBalance" FROM public.creator_wallets WHERE "CreatorId" = 'aaaa0000-0000-0000-0000-000000000002'),
  70.00,
  'creator wallet AvailableBalance credited 70.00'
);

-- 6. wallet_transactions 'gift' row for the creator share.
SELECT is(
  (SELECT "Amount" FROM public.wallet_transactions WHERE "ActorId" = 'aaaa0000-0000-0000-0000-000000000001' AND "TransactionType" = 'gift' ORDER BY "CreatedAt" DESC LIMIT 1),
  70.00,
  'wallet_transactions has a gift row of 70.00'
);

-- 7. platform_revenue recorded 30.
SELECT is(
  (SELECT "Amount" FROM public.platform_revenue WHERE "SourceType" = 'gift' ORDER BY "CreatedAt" DESC LIMIT 1),
  30.00,
  'platform_revenue recorded 30.00'
);

-- 8. Room GiftCount incremented.
SELECT is(
  (SELECT "GiftCount" FROM public.live_audio_rooms WHERE "Id" = 'bbbb0000-0000-0000-0000-000000000001'),
  1,
  'room GiftCount incremented to 1'
);

-- 9. Rounding: a 7-coin gift splits 4.90 / 2.10, sum exactly 7.00.
SELECT ok(
  (public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                    'cccc0000-0000-0000-0000-000000000002'::uuid, 1) ->> 'ok')::boolean,
  '7-coin gift sends successfully'
);
SELECT is(
  (SELECT "CreatorShare" + "PlatformShare" FROM public.gift_transactions WHERE "GiftId" = 'cccc0000-0000-0000-0000-000000000002' ORDER BY "CreatedAt" DESC LIMIT 1),
  7.00,
  '7-coin gift: creator + platform == 7.00 exactly (no rounding loss)'
);

-- 10. Insufficient balance is rejected and balance is untouched.
--     (Sender now has 500 - 100 - 7 = 393; a 100-coin gift must fail.)
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                   'cccc0000-0000-0000-0000-000000000001'::uuid, 5) ->> 'reason',
  'insufficient_coins',
  '500-coin gift with 393 balance returns insufficient_coins'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  393,
  'balance unchanged after rejected send'
);

-- 11. Atomic debit: balance of exactly one gift — first send succeeds,
--     second send MUST fail and balance must never go negative.
UPDATE public.coins SET "Balance" = 5 WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001';
SELECT ok(
  (public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                    'cccc0000-0000-0000-0000-000000000003'::uuid, 1) ->> 'ok')::boolean,
  'atomic: first send with exact balance 5 succeeds'
);
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                   'cccc0000-0000-0000-0000-000000000003'::uuid, 1) ->> 'reason',
  'insufficient_coins',
  'atomic: second send with 0 balance returns insufficient_coins'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  0,
  'atomic: balance is 0, never negative (no overdraft)'
);

-- 12. GiftsEnabled=false rejects with gifts_disabled and no debit.
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000002'::uuid,
                   'cccc0000-0000-0000-0000-000000000001'::uuid, 1) ->> 'reason',
  'gifts_disabled',
  'room with GiftsEnabled=false returns gifts_disabled'
);

-- 13. Rate limit: backfill 40 transactions in the last minute for a
--     dedicated user, then the next send must return gift_rate_limit.
DO $$
DECLARE i integer;
BEGIN
  FOR i IN 1..40 LOOP
    INSERT INTO public.gift_transactions ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId",
      "CoinCost", "CreatorShare", "PlatformShare", "Status", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000003',
            'aaaa0000-0000-0000-0000-000000000002', 'cccc0000-0000-0000-0000-000000000001',
            'bbbb0000-0000-0000-0000-000000000001', 1, 0.70, 0.30, 'completed', now(), now());
  END LOOP;
END $$;
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                   'cccc0000-0000-0000-0000-000000000001'::uuid, 1) ->> 'reason',
  'gift_rate_limit',
  '41st gift in one minute returns gift_rate_limit'
);

-- 14. Inactive gift is rejected.
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000001'::uuid,
                   'cccc0000-0000-0000-0000-000000000004'::uuid, 1) ->> 'reason',
  'gift_missing',
  'inactive gift returns gift_missing'
);

-- 15. Missing room is rejected.
SELECT is(
  public.send_gift('bbbb0000-0000-0000-0000-000000000099'::uuid,
                   'cccc0000-0000-0000-0000-000000000001'::uuid, 1) ->> 'reason',
  'room_missing',
  'unknown room returns room_missing'
);

-- 16. Structural guard: the function must contain the atomic guarded
--     debit (single UPDATE with "Balance" >= v_cost + IF NOT FOUND) and
--     must NOT contain the old check-then-act pattern.
SELECT ok(
  pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
    LIKE '%"UserId" = v_uid AND "Balance" >= v_cost%'
    AND pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
        LIKE '%IF NOT FOUND THEN%',
  'function uses atomic guarded debit (WHERE Balance >= v_cost + IF NOT FOUND)'
);
SELECT ok(
  NOT pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
      LIKE '%IF NOT EXISTS (SELECT 1 FROM public.coins WHERE "UserId" = v_uid AND "Balance" >= v_cost)%',
  'function does NOT use the check-then-act balance pattern'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
    LIKE '%gift_rate_limit%',
  'function contains the 40/min gift_rate_limit guard'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
    LIKE '%gifts_disabled%',
  'function contains the GiftsEnabled gifts_disabled guard'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
    LIKE '%round(v_cost * 0.70, 2)%'
    AND pg_get_functiondef('rpc_internal.send_gift(uuid,uuid,integer)'::regprocedure)
        LIKE '%round(v_cost * 0.30, 2)%',
  'function splits the FULL cost 70/30'
);

SELECT * FROM finish();
ROLLBACK;

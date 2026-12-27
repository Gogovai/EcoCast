-- ═════════════════════════════════════════════════════════════════════
-- security_test — SQL-level integration tests (pgTAP)
--
-- Converts the manual security verification into regression protection:
--
--   PAYMENTS
--     • Stripe idempotency (record_stripe_coin_purchase, per session)
--     • Paystack idempotency (complete_paystack_charge, per reference)
--     • amount mismatch (webhook amount ≠ priced amount → never credited)
--     • refunds (Paystack + Stripe, exactly-once, clamped at zero)
--     • unauthorized RPC access (webhook RPCs are service_role only;
--       the free-coin purchase_coins hole stays closed)
--
--   RLS
--     • anonymous → denied (no table grants on sensitive data)
--     • user A → own records visible
--     • user A → user B records denied (SELECT/UPDATE/DELETE)
--     • creator → permitted creator operations (request_withdrawal)
--     • admin → permitted admin operations (has_admin_permission,
--       admin_set_role, platform_revenue visibility); non-admin denied
--
--   LIVEKIT (the DB membership/role model the livekit-token Edge
--   Function trusts — publish is host/co_host/speaker only)
--     • listener → subscribe-only (Role 'listener')
--     • speaker  → publish (Role 'speaker')
--     • co-host  → publish (Role 'co_host')
--     • host     → publish (HostCreatorId / Role 'host')
--     • non-member → denied (no membership row → no publish)
--     • ended room → denied ('not_live' on speak/chat; host-only end)
--
-- Everything runs inside BEGIN/ROLLBACK so no fixture data or ledger
-- writes persist on the database under test.
-- ═════════════════════════════════════════════════════════════════════

BEGIN;

-- ── Fixtures ──────────────────────────────────────────────────────────
DO $$
BEGIN
  -- Auth identities first (public.users has an FK back to auth.users).
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
          'sec-a@test.local', 'x', now(), '{"full_name":"User A"}',
          'authenticated', 'authenticated', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
          'sec-b@test.local', 'x', now(), '{"full_name":"User B"}',
          'authenticated', 'authenticated', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
          'sec-creator@test.local', 'x', now(), '{"full_name":"Creator"}',
          'authenticated', 'authenticated', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000000',
          'sec-admin@test.local', 'x', now(), '{"full_name":"Admin"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- App users: A (listener), B (listener), CR (creator), AD (admin).
  -- UPSERT (not DO NOTHING): the auth.users trigger `on_auth_user_created`
  -- auto-creates the public.users row as role 'listener' first, so the
  -- role-dependent fixtures must force the intended role.
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', 'sec-a@test.local', 'sec_a', 'User A', 'listener', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000002', 'sec-b@test.local', 'sec_b', 'User B', 'listener', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000003', 'sec-creator@test.local', 'sec_cr', 'Creator', 'creator', now(), now()),
         ('aaaa0000-0000-0000-0000-000000000004', 'sec-admin@test.local', 'sec_ad', 'Admin', 'admin', now(), now())
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email, username = EXCLUDED.username,
    full_name = EXCLUDED.full_name, role = EXCLUDED.role, updated_at = now();

  -- Simulate a malicious user setting their own editable Auth metadata to
  -- claim an admin role. The public.users.role remains the trusted listener role.
  UPDATE auth.users
  SET raw_user_meta_data = COALESCE(raw_user_meta_data, '{}'::jsonb)
                          || '{"role":"admin"}'::jsonb
  WHERE id = 'aaaa0000-0000-0000-0000-000000000001';

  -- Draft podcast/episode used to verify private episode-stat authorization.
  INSERT INTO public.podcasts
    ("Id", "CreatorId", "Title", "Category", "Language", "IsPublic", "IsVerified",
     "FollowersCount", "EpisodeCount", "TotalPlays", "CreatedAt", "Status")
  VALUES
    ('bbbb0000-0000-0000-0000-000000000021',
     'aaaa0000-0000-0000-0000-000000000003',
     'Security Test Draft Podcast', 'test', 'en', false, false, 0, 0, 0, now(), 'draft')
  ON CONFLICT ("Id") DO NOTHING;

  INSERT INTO public.episodes
    ("Id", "PodcastId", "Title", "Status", "PlayCount", "IsPublished", "CreatedAt")
  VALUES
    ('cccc0000-0000-0000-0000-000000000021',
     'bbbb0000-0000-0000-0000-000000000021',
     'Security Test Draft Episode', 'draft', 0, false, now())
  ON CONFLICT ("Id") DO NOTHING;

  -- Coin wallets: A = 1000, B = 500, CR = 0.
  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased", "TotalSpent",
                            "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000001', 1000, 0, 0, 0, 'USD', now(), now(), now()),
         (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000002', 500, 0, 0, 0, 'USD', now(), now(), now()),
         (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000003', 0, 0, 0, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;

  -- Creator wallets: CR (500 available, for the withdrawal test) and B
  -- (0, so B has an own wallet_transaction for the RLS isolation tests).
  INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
      "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings", "MonthlyEarnings", "TotalGifts",
      "CreatedAt", "UpdatedAt")
  VALUES ('ffff0000-0000-0000-0000-000000000001', 'aaaa0000-0000-0000-0000-000000000002',
          0, 0, 0, 0, 0, 0, 0, now(), now()),
         ('ffff0000-0000-0000-0000-000000000002', 'aaaa0000-0000-0000-0000-000000000003',
          500, 0, 500, 0, 0, 0, 0, now(), now())
  ON CONFLICT ("CreatorId") DO NOTHING;

  -- One of B's own wallet_transactions (must be invisible to A).
  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
      "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES ('eeee0000-0000-0000-0000-000000000001', 'ffff0000-0000-0000-0000-000000000001',
          'aaaa0000-0000-0000-0000-000000000002', 'topUp', 50, 'fixture', 'completed', now(), now())
  ON CONFLICT ("Id") DO NOTHING;

  -- Push tokens: A and B each own one device.
  INSERT INTO public.push_tokens (user_id, token, platform, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', 'tok-a', 'android', now()),
         ('aaaa0000-0000-0000-0000-000000000002', 'tok-b', 'ios', now())
  ON CONFLICT (user_id, token) DO NOTHING;

  -- Admin matrix: AD is an 'admin' tier.
  INSERT INTO public.admin_permissions (user_id, tier)
  VALUES ('aaaa0000-0000-0000-0000-000000000004', 'admin')
  ON CONFLICT (user_id) DO NOTHING;

  -- Gift catalog + one gift transaction so platform_revenue has data for
  -- the admin-visibility test (and satisfies any FK on TransactionId).
  INSERT INTO public.gift_catalog ("Id", "Name", "Description", "Icon", "Animation", "CoinCost",
                                   "Rarity", "Category", "Status", "CreatedAt", "UpdatedAt")
  VALUES ('cccc0000-0000-0000-0000-000000000001', 'Security Diamond', 'pgTAP fixture',
          'diamond_rounded', 'sparkle', 100, 'legendary', 'premium', 'active', now(), now())
  ON CONFLICT ("Id") DO NOTHING;

  INSERT INTO public.gift_transactions ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId",
      "CoinCost", "CreatorShare", "PlatformShare", "Status", "CreatedAt", "UpdatedAt")
  VALUES ('dddd0000-0000-0000-0000-000000000001', 'aaaa0000-0000-0000-0000-000000000003',
          'aaaa0000-0000-0000-0000-000000000003', 'cccc0000-0000-0000-0000-000000000001',
          'bbbb0000-0000-0000-0000-000000000011', 50, 35.00, 15.00, 'completed', now(), now())
  ON CONFLICT ("Id") DO NOTHING;

  INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType",
      "CreatedAt", "UpdatedAt")
  VALUES ('eeee0000-0000-0000-0000-000000000002', 'dddd0000-0000-0000-0000-000000000001',
          15.00, 'gift', now(), now())
  ON CONFLICT ("Id") DO NOTHING;

  -- Live rooms: R1 (host CR, live) and R2 (host CR, live).
  INSERT INTO public.live_audio_rooms ("Id", "HostCreatorId", "Title", "Category", "Language",
      "Status", "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
      "SpeakerCount", "CreatedAt", "StartedAt", "IsLocked", "HostMicMuted", "SlowModeEnabled",
      "SlowModeSeconds", "FollowersOnly", "ChatMode", "LastHeartbeatAt", "GiftsEnabled",
      "StageRequestsEnabled", "MaxSpeakers")
  VALUES ('bbbb0000-0000-0000-0000-000000000011', 'aaaa0000-0000-0000-0000-000000000003',
          'Security Room 1', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
          now(), now(), false, false, false, 0, false, 'normal', now(), true, true, 8),
         ('bbbb0000-0000-0000-0000-000000000012', 'aaaa0000-0000-0000-0000-000000000003',
          'Security Room 2', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
          now(), now(), false, false, false, 0, false, 'normal', now(), true, true, 8),
          ('bbbb0000-0000-0000-0000-000000000013', 'aaaa0000-0000-0000-0000-000000000003',
           'Security Room 3', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
           now(), now(), false, false, false, 0, true, 'normal', now(), true, true, 8)
  ON CONFLICT ("Id") DO NOTHING;

  -- The production start_live_room RPC seeds eight seats. Mirror that here
  -- because these tests create rooms directly to isolate the membership RPCs.
  INSERT INTO public.live_callin_slots (room_id, slot_index)
  SELECT room_id, slot_index
  FROM unnest(ARRAY[
    'bbbb0000-0000-0000-0000-000000000011'::uuid,
    'bbbb0000-0000-0000-0000-000000000012'::uuid,
    'bbbb0000-0000-0000-0000-000000000013'::uuid
  ]) AS rooms(room_id)
  CROSS JOIN generate_series(0, 7) AS seats(slot_index)
  ON CONFLICT DO NOTHING;

  -- Historical memberships model users who left and later rejoined.
  INSERT INTO public.live_room_members
    ("Id", "RoomId", "UserId", "Role", "JoinedAt", "LeftAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), 'bbbb0000-0000-0000-0000-000000000011',
     'aaaa0000-0000-0000-0000-000000000001', 'listener',
     now() - interval '2 hours', now() - interval '1 hour', false,
     now() - interval '2 hours', now() - interval '1 hour'),
    (gen_random_uuid(), 'bbbb0000-0000-0000-0000-000000000012',
     'aaaa0000-0000-0000-0000-000000000001', 'listener',
     now() - interval '2 hours', now() - interval '1 hour', false,
     now() - interval '2 hours', now() - interval '1 hour')
  ON CONFLICT DO NOTHING;

  -- Host membership row for R1 (the livekit-token mayPublish check also
  -- treats the owner as publish-allowed via HostCreatorId).
  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt",
      "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), 'bbbb0000-0000-0000-0000-000000000011',
          'aaaa0000-0000-0000-0000-000000000003', 'host', now(), false, now(), now())
  ON CONFLICT DO NOTHING;
END $$;

SELECT plan(148);

-- ═════════════════════════════════════════════════════════════════════
-- A. PAYMENTS — Stripe idempotency
-- ═════════════════════════════════════════════════════════════════════
SELECT is(
  (public.record_stripe_coin_purchase('aaaa0000-0000-0000-0000-000000000001', 200, 'cs_test_1') ->> 'ok')::boolean,
  true,
  'stripe: first webhook credit succeeds'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1200,
  'stripe: balance credited 1000 + 200 = 1200'
);
SELECT is(
  (public.record_stripe_coin_purchase('aaaa0000-0000-0000-0000-000000000001', 200, 'cs_test_1') ->> 'already')::boolean,
  true,
  'stripe: replay of the same session is a no-op (already=true)'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1200,
  'stripe: no double credit on replay'
);
SELECT is(
  (SELECT count(*) FROM public.coin_purchases WHERE session_id = 'cs_test_1' AND status = 'completed'),
  1::bigint,
  'stripe: exactly one ledger row per session'
);

-- ═════════════════════════════════════════════════════════════════════
-- B. PAYMENTS — Paystack idempotency
-- ═════════════════════════════════════════════════════════════════════
SELECT is(
  (public.record_paystack_charge('aaaa0000-0000-0000-0000-000000000001', 150, 'ref_pay_1', 1000) ->> 'ok')::boolean,
  true,
  'paystack: pending charge recorded'
);
SELECT is(
  (public.complete_paystack_charge('ref_pay_1', 1000) ->> 'coins')::integer,
  150,
  'paystack: matching webhook amount credits 150 coins'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1350,
  'paystack: balance 1200 + 150 = 1350'
);
SELECT is(
  (public.complete_paystack_charge('ref_pay_1', 1000) ->> 'already')::boolean,
  true,
  'paystack: replay of the same reference no-ops (already=true)'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1350,
  'paystack: no double credit on replay'
);

-- ═════════════════════════════════════════════════════════════════════
-- C. PAYMENTS — amount mismatch (webhook amount ≠ priced amount)
-- ═════════════════════════════════════════════════════════════════════
SELECT is(
  (public.record_paystack_charge('aaaa0000-0000-0000-0000-000000000001', 100, 'ref_pay_2', 700) ->> 'ok')::boolean,
  true,
  'paystack: second pending charge recorded'
);
SELECT is(
  public.complete_paystack_charge('ref_pay_2', 999) ->> 'reason',
  'amount_mismatch',
  'paystack: webhook amount that does not match the priced amount is rejected'
);
SELECT is(
  (SELECT status FROM public.coin_purchases WHERE session_id = 'ref_pay_2'),
  'pending',
  'paystack: mismatched charge stays pending (never credited)'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1350,
  'paystack: balance unchanged after amount mismatch'
);

-- ═════════════════════════════════════════════════════════════════════
-- D. PAYMENTS — refunds (exactly-once, clamped at zero)
-- ═════════════════════════════════════════════════════════════════════
SELECT is((public.reconcile_paystack_refund('ref_pay_1',1)->>'coins_reversed')::int,0,'sub-coin refund carries forward');
SELECT is((public.reconcile_paystack_refund('ref_pay_1',335)->>'coins_reversed')::int,50,'partial refund reverses proportional whole coins');
SELECT is((public.reconcile_paystack_refund('ref_pay_1',335)->>'already')::boolean,true,'duplicate partial refund is idempotent');
SELECT is((public.reconcile_paystack_refund('ref_pay_1',10)->>'already')::boolean,true,'late snapshot cannot reverse twice');
SELECT is(public.reconcile_paystack_refund('ref_pay_1',1001)->>'reason','invalid_refund_total','over-refund rejected');
SELECT is((SELECT refunded_cents FROM public.coin_purchases WHERE session_id='ref_pay_1'),335,'failed and stale updates preserve total');
SELECT is(public.reconcile_paystack_refund('ref_pay_2',10)->>'reason','unsettled_purchase','pending purchase cannot be reversed');
SELECT is(has_function_privilege('authenticated','public.reconcile_paystack_refund(text,integer)','EXECUTE'),false,'wallet adjustment is service only');
SELECT is(has_function_privilege('anon','public.reconcile_paystack_refund(text,integer)','EXECUTE'),false,'anonymous adjustment denied');
SELECT is(
  (public.refund_paystack_charge('ref_pay_1') ->> 'coins_reversed')::integer,
  100,
  'paystack: full refund reverses only the remaining 100 coins'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1200,
  'paystack: balance 1350 - 150 = 1200 after refund'
);
SELECT is(
  (public.refund_paystack_charge('ref_pay_1') ->> 'already')::boolean,
  true,
  'paystack: second refund for the same reference no-ops (exactly-once)'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1200,
  'paystack: no double reversal'
);
SELECT is(
  (public.record_coin_purchase_payment_intent('cs_test_1', 'pi_test_1') ->> 'ok')::boolean,
  true,
  'stripe: payment intent linked to the purchase for refund matching'
);
SELECT is(
  (public.refund_stripe_coin_purchase('pi_test_1') ->> 'coins_reversed')::integer,
  200,
  'stripe: charge.refunded reverses 200 coins'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1000,
  'stripe: balance 1200 - 200 = 1000 after refund'
);
SELECT is(
  (public.refund_stripe_coin_purchase('pi_test_1') ->> 'already')::boolean,
  true,
  'stripe: second refund by the same payment intent no-ops (exactly-once)'
);
SELECT is(
  (SELECT "Balance" FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'),
  1000,
  'stripe: no double reversal'
);

-- ═════════════════════════════════════════════════════════════════════
-- E. PAYMENTS — unauthorized RPC access (webhook RPCs are service_role only)
-- ═════════════════════════════════════════════════════════════════════
SELECT is(has_function_privilege('authenticated', 'record_stripe_coin_purchase(uuid,integer,text)', 'EXECUTE'), false,
  'authenticated cannot execute record_stripe_coin_purchase');
SELECT is(has_function_privilege('anon', 'record_stripe_coin_purchase(uuid,integer,text)', 'EXECUTE'), false,
  'anon cannot execute record_stripe_coin_purchase');
SELECT is(has_function_privilege('authenticated', 'grant_premium(uuid,text,text,timestamptz,text,text,text)', 'EXECUTE'), false,
  'authenticated cannot self-grant premium');
SELECT is(has_function_privilege('authenticated', 'record_paystack_charge(uuid,integer,text,integer)', 'EXECUTE'), false,
  'authenticated cannot write pending paystack charges');
SELECT is(has_function_privilege('authenticated', 'complete_paystack_charge(text,integer)', 'EXECUTE'), false,
  'authenticated cannot complete a paystack charge');
SELECT is(has_function_privilege('authenticated', 'refund_paystack_charge(text)', 'EXECUTE'), false,
  'authenticated cannot refund a paystack charge');
SELECT is(has_function_privilege('authenticated', 'refund_stripe_coin_purchase(text)', 'EXECUTE'), false,
  'authenticated cannot refund a stripe purchase');
SELECT is(has_function_privilege('authenticated', 'record_coin_purchase_payment_intent(text,text)', 'EXECUTE'), false,
  'authenticated cannot attach payment intents');
SELECT is(has_function_privilege('authenticated', 'purchase_coins(integer)', 'EXECUTE'), false,
  'free-coin hole stays closed: authenticated cannot call purchase_coins');
SELECT is(has_function_privilege('service_role', 'record_stripe_coin_purchase(uuid,integer,text)', 'EXECUTE'), true,
  'service_role (webhook) can execute record_stripe_coin_purchase');

-- ═════════════════════════════════════════════════════════════════════
-- F. RLS — anonymous is denied (behavioral: RLS hides rows and blocks
--    writes. Supabase's default table ACLs still grant anon table
--    access on legacy tables, so RLS — not table grants — is the actual
--    protection; 20260828000000 fixed the equivalent function-grant
--    leak for RPCs.)
-- ═════════════════════════════════════════════════════════════════════
SET LOCAL ROLE anon;

SELECT is((SELECT count(*) FROM public.coins), 0::bigint,
  'anon sees no coin rows (RLS)');
-- anon INSERT raises 42501 (RLS WITH CHECK violation) — assert the denial.
CREATE TEMP TABLE tmp_ins_denied (denied boolean);
DO $$
BEGIN
  BEGIN
    INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased",
      "TotalSpent", "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), 'aaaa0000-0000-0000-0000-000000000099', 999, 0, 0, 0,
            'USD', now(), now(), now());
    INSERT INTO tmp_ins_denied VALUES (false); -- should never run
  EXCEPTION WHEN insufficient_privilege THEN
    INSERT INTO tmp_ins_denied VALUES (true);
  END;
END $$;
SELECT is((SELECT denied FROM tmp_ins_denied), true,
  'anon cannot insert coins (RLS denial)');

-- Phase 0 revoked UPDATE on coins from anon/authenticated entirely — a
-- direct UPDATE now raises 42501 (privilege), not an RLS-filtered 0 rows.
CREATE TEMP TABLE tmp_upd_denied (denied boolean);
DO $$
BEGIN
  BEGIN
    UPDATE public.coins SET "Balance" = 0
    WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001';
    INSERT INTO tmp_upd_denied VALUES (false); -- should never run
  EXCEPTION WHEN insufficient_privilege THEN
    INSERT INTO tmp_upd_denied VALUES (true);
  END;
END $$;
SELECT is((SELECT denied FROM tmp_upd_denied), true,
  'anon cannot update coins (privilege revoked, Phase 0)');
SELECT is((SELECT count(*) FROM public.wallet_transactions), 0::bigint,
  'anon sees no wallet_transactions (RLS)');
SELECT is((SELECT count(*) FROM public.push_tokens), 0::bigint,
  'anon sees no push_tokens (RLS)');
SELECT is((SELECT count(*) FROM public.coin_purchases), 0::bigint,
  'anon sees no coin_purchases (RLS)');
SELECT ok(not has_any_column_privilege('anon','public.live_audio_rooms','select'),
  'anonymous visitors cannot read any live room column');
SELECT is(has_function_privilege('anon', 'join_live_room(uuid)', 'EXECUTE'), false,
  'anon cannot execute room RPCs');
SELECT is(has_function_privilege('anon', 'public.cancel_fan_club_membership(uuid)', 'EXECUTE'), false,
  'anon cannot cancel a fan club membership');
SELECT is(has_function_privilege('authenticated', 'public.cancel_fan_club_membership(uuid)', 'EXECUTE'), true,
  'authenticated users can cancel their own fan club membership');
SELECT is(has_function_privilege('anon', 'public.join_fan_club(uuid)', 'EXECUTE'), false,
  'anon cannot join a fan club');
SELECT is(has_function_privilege('authenticated', 'public.join_fan_club(uuid)', 'EXECUTE'), true,
  'authenticated users can join a fan club');
SELECT is(has_function_privilege('anon', 'public.send_super_chat(bigint,text,integer)', 'EXECUTE'), false,
  'anon cannot send super chats');
SELECT is(has_function_privilege('authenticated', 'public.send_super_chat(bigint,text,integer)', 'EXECUTE'), true,
  'authenticated users can send super chats');
SELECT is(has_function_privilege('anon', 'public.community_like_counter()', 'EXECUTE'), false,
  'anon cannot call the community like trigger directly');
SELECT is(has_function_privilege('authenticated', 'public.community_like_counter()', 'EXECUTE'), false,
  'authenticated users cannot call the community like trigger directly');
SELECT is(has_function_privilege('anon', 'public.community_reply_counter()', 'EXECUTE'), false,
  'anon cannot call the community reply trigger directly');
SELECT is(has_function_privilege('authenticated', 'public.community_reply_counter()', 'EXECUTE'), false,
  'authenticated users cannot call the community reply trigger directly');
SELECT throws_ok(
  $q$SELECT public.get_episode_stats('cccc0000-0000-0000-0000-000000000021'::uuid)$q$,
  'not_allowed',
  'anonymous caller cannot read draft episode stats'
);
RESET ROLE;

-- ═════════════════════════════════════════════════════════════════════
-- G. RLS — user A sees own records, never user B's
-- ═════════════════════════════════════════════════════════════════════
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((SELECT count(*) FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001'), 1::bigint,
  'A sees their own coins row');
SELECT is((SELECT count(*) FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000002'), 0::bigint,
  'A cannot see B coins');
SELECT is((SELECT count(*) FROM public.push_tokens WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001'), 1::bigint,
  'A sees their own push token');
SELECT is((SELECT count(*) FROM public.push_tokens WHERE user_id = 'aaaa0000-0000-0000-0000-000000000002'), 0::bigint,
  'A cannot see B push tokens');
SELECT is((SELECT count(*) FROM public.coin_purchases WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001'), 3::bigint,
  'A sees their own purchase history (2 paystack + 1 stripe)');
SELECT is((SELECT count(*) FROM public.coin_purchases WHERE user_id = 'aaaa0000-0000-0000-0000-000000000002'), 0::bigint,
  'A cannot see B purchase history');
SELECT is((SELECT count(*) FROM public.wallet_transactions WHERE "ActorId" = 'aaaa0000-0000-0000-0000-000000000001'), 5::bigint,
  'A sees their own wallet transactions');
SELECT is((SELECT count(*) FROM public.wallet_transactions WHERE "ActorId" = 'aaaa0000-0000-0000-0000-000000000002'), 0::bigint,
  'A cannot see B wallet transactions');
-- Phase 0 revoked UPDATE on coins/creator_wallets from authenticated: even
-- a user's OWN wallet row cannot be tampered with directly (minting hole).
CREATE TEMP TABLE tmp_a_upd (denied boolean);
DO $$
BEGIN
  BEGIN
    UPDATE public.coins SET "Balance" = "Balance" + 1
    WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000002';
    INSERT INTO tmp_a_upd VALUES (false); -- should never run
  EXCEPTION WHEN insufficient_privilege THEN
    INSERT INTO tmp_a_upd VALUES (true);
  END;
END $$;
SELECT is((SELECT denied FROM tmp_a_upd), true,
  'A cannot UPDATE B coins (privilege revoked, Phase 0)');

-- Self-tamper guard: a user cannot UPDATE their OWN coins row either.
CREATE TEMP TABLE tmp_own_upd (denied boolean);
DO $$
BEGIN
  BEGIN
    UPDATE public.coins SET "Balance" = 999999
    WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000001';
    INSERT INTO tmp_own_upd VALUES (false); -- should never run
  EXCEPTION WHEN insufficient_privilege THEN
    INSERT INTO tmp_own_upd VALUES (true);
  END;
END $$;
SELECT is((SELECT denied FROM tmp_own_upd), true,
  'A cannot inflate their OWN coin balance (privilege revoked, Phase 0)');

CREATE TEMP TABLE tmp_own_wal_upd (denied boolean);
DO $$
BEGIN
  BEGIN
    UPDATE public.creator_wallets SET "AvailableBalance" = 999999
    WHERE "CreatorId" = 'aaaa0000-0000-0000-0000-000000000001';
    INSERT INTO tmp_own_wal_upd VALUES (false); -- should never run
  EXCEPTION WHEN insufficient_privilege THEN
    INSERT INTO tmp_own_wal_upd VALUES (true);
  END;
END $$;
SELECT is((SELECT denied FROM tmp_own_wal_upd), true,
  'A cannot inflate their OWN creator wallet (privilege revoked, Phase 0)');

CREATE TEMP TABLE tmp_a_del (n integer);
DO $$
DECLARE v integer;
BEGIN
  WITH del AS (
    DELETE FROM public.push_tokens
    WHERE user_id = 'aaaa0000-0000-0000-0000-000000000002'
    RETURNING 1
  ) SELECT count(*)::integer INTO v FROM del;
  INSERT INTO tmp_a_del VALUES (v);
END $$;
SELECT is((SELECT n FROM tmp_a_del), 0,
  'A cannot DELETE B push tokens (RLS blocks the write)');

RESET ROLE;
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000002","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((SELECT count(*) FROM public.wallet_transactions WHERE "ActorId" = 'aaaa0000-0000-0000-0000-000000000002'), 1::bigint,
  'B sees their own wallet transaction (fixture)');
SELECT is((SELECT count(*) FROM public.coins WHERE "UserId" = 'aaaa0000-0000-0000-0000-000000000002'), 1::bigint,
  'B sees their own coins row');

RESET ROLE;

-- ═════════════════════════════════════════════════════════════════════
-- H. RLS — creator is permitted creator operations, listener is not
-- ═════════════════════════════════════════════════════════════════════
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is(public.request_withdrawal(100, 'bank', 'acc-123') ->> 'reason', 'currency_unavailable',
  'a USD wallet cannot fund a GHS withdrawal');
RESET ROLE;
UPDATE public.coins SET "Currency"='GHS'
 WHERE "UserId"='aaaa0000-0000-0000-0000-000000000003';
SET LOCAL ROLE authenticated;

SELECT is((public.request_withdrawal(100, 'bank', 'acc-123') ->> 'ok')::boolean, true,
  'creator can request a withdrawal');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is(public.request_withdrawal(100, 'bank', 'acc-123') ->> 'reason', 'not_creator',
  'listener cannot request a withdrawal');
SELECT throws_ok(
  $q$SELECT public.get_engagement_intel('aaaa0000-0000-0000-0000-000000000003'::uuid, 30)$q$,
  'not_allowed',
  'listener cannot read another creator engagement analytics'
);
SELECT throws_ok(
  $q$SELECT public.get_episode_stats('cccc0000-0000-0000-0000-000000000021'::uuid)$q$,
  'not_allowed',
  'listener cannot read another creator draft episode stats'
);
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT ok(
  public.get_engagement_intel('aaaa0000-0000-0000-0000-000000000003'::uuid, 30) IS NOT NULL,
  'creator can read their own engagement analytics'
);
SELECT ok(
  public.get_episode_stats('cccc0000-0000-0000-0000-000000000021'::uuid) IS NOT NULL,
  'creator can read their own draft episode stats'
);
SELECT is(
  (SELECT status::text FROM public.moderation_queue
   WHERE content_id = 'bbbb0000-0000-0000-0000-000000000021'::uuid
     AND content_type = 'podcast'::public.moderation_content_type),
  'auto_approved',
  'draft podcast insert creates a moderation queue record'
);
SELECT is(
  (SELECT status::text FROM public.moderation_queue
   WHERE content_id = 'cccc0000-0000-0000-0000-000000000021'::uuid
     AND content_type = 'episode'::public.moderation_content_type),
  'auto_approved',
  'draft episode insert creates a moderation queue record'
);
RESET ROLE;

-- ═════════════════════════════════════════════════════════════════════
-- I. RLS — admin is permitted admin operations, non-admin is denied
-- ═════════════════════════════════════════════════════════════════════
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000004","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is(public.has_admin_permission('admin'), true,
  'admin passes has_admin_permission(''admin'')');
SELECT is(public.get_admin_tier(), 'admin',
  'admin tier resolves to admin');
SELECT throws_ok(
  $$SELECT public.admin_set_role(auth.uid(), 'creator')$$,
  'Staff roles require tier management or user is missing',
  'ordinary role editing cannot overwrite an admin account role');
SELECT is(public.admin_set_role('aaaa0000-0000-0000-0000-000000000002', 'creator'), true,
  'admin can change another user''s role');
SELECT is((SELECT count(*) FROM public.platform_revenue
           WHERE "Id" = 'eeee0000-0000-0000-0000-000000000002'), 1::bigint,
  'admin can read platform_revenue');
RESET ROLE;

SELECT is((SELECT role FROM public.users WHERE id = 'aaaa0000-0000-0000-0000-000000000002'), 'creator',
  'target user role was updated by the admin');

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.admin_set_role('aaaa0000-0000-0000-0000-000000000002', 'listener')$$,
  'forbidden',
  'non-admin is rejected by admin RPCs'
);
SELECT is(public.is_admin('aaaa0000-0000-0000-0000-000000000001'::uuid), false,
  'user-editable Auth metadata cannot grant administrator privileges');
SELECT is(public.has_admin_permission('admin'), false,
  'non-admin fails has_admin_permission(''admin'')');
SELECT is((SELECT count(*) FROM public.platform_revenue), 0::bigint,
  'non-admin cannot read platform_revenue (RLS)');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM public.admin_permissions), 0::bigint,
  'authenticated cannot read admin_permissions (RLS)');
RESET ROLE;

-- ═════════════════════════════════════════════════════════════════════
-- J. LIVEKIT — the DB membership/role model the edge function trusts
--    (publish = host / co_host / speaker only; ended rooms are denied)
-- ═════════════════════════════════════════════════════════════════════
-- Host: publish is allowed via HostCreatorId + the host membership row.
-- The app uses start_live_room; these fixtures insert explicit IDs and seed
-- call-in seats so the membership RPCs can be tested in isolation.
SELECT is((SELECT "Role" FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000003'),
  'host',
  'host membership row has Role host (publish allowed)');
SELECT is(
  (SELECT "HostCreatorId" = 'aaaa0000-0000-0000-0000-000000000003'
   FROM public.live_audio_rooms WHERE "Id" = 'bbbb0000-0000-0000-0000-000000000011'),
  true,
  'room owner resolves publish=true via HostCreatorId even without a member row'
);

-- Listener: joins as subscribe-only.
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((public.join_live_room('bbbb0000-0000-0000-0000-000000000011') ->> 'ok')::boolean, true,
  'listener can join a live room');
RESET ROLE;

SELECT is((SELECT "Role" FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
              AND "LeftAt" IS NULL),
  'listener',
  'joiner becomes Role listener → subscribe-only (publish=false)'
);

-- Speaker: host invite grants publish.
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((public.invite_speaker('bbbb0000-0000-0000-0000-000000000011',
                                 'aaaa0000-0000-0000-0000-000000000001') ->> 'ok')::boolean, true,
  'host can invite a speaker');
RESET ROLE;

SELECT is((SELECT "Role" FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
              AND "LeftAt" IS NULL),
  'listener',
  'an invitation alone does not grant microphone publishing before consent'
);
SELECT is((SELECT count(*) FROM public.live_room_members
            WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
              AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
              AND "LeftAt" IS NULL),
  1::bigint,
  'invite updates only the active membership row when history exists'
);

-- A host can publish, a joined listener can read the current passage, and
-- a listener cannot overwrite or read another room's selection.
select set_config('request.jwt.claims','{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}',true);
set local role authenticated;
insert into public.live_room_scriptures(room_id,passage)
select "PublicId",'{"reference":"Matthew 3:4"}'::jsonb from public.live_audio_rooms
where "Id" in ('bbbb0000-0000-0000-0000-000000000011','bbbb0000-0000-0000-0000-000000000012');
select is((select count(*) from public.live_room_scriptures where passage->>'reference'='Matthew 3:4'),2::bigint,'host reads both published passages');
reset role;
select set_config('request.jwt.claims','{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}',true);
set local role authenticated;
select is((select count(*) from public.live_room_scriptures where room_id=(select "PublicId" from public.live_audio_rooms where "Id"='bbbb0000-0000-0000-0000-000000000011')),1::bigint,'joined listener reads shared scripture');
select is((select count(*) from public.live_room_scriptures where room_id=(select "PublicId" from public.live_audio_rooms where "Id"='bbbb0000-0000-0000-0000-000000000012')),0::bigint,'another room scripture is hidden');
with updated as (update public.live_room_scriptures set passage=null returning room_id)
select is((select count(*) from updated),0::bigint,'listener cannot clear host scripture');
reset role;

-- Co-host: host promotes.
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((public.set_member_role('bbbb0000-0000-0000-0000-000000000011',
                                  'aaaa0000-0000-0000-0000-000000000001', 'co_host') ->> 'ok')::boolean, true,
  'host can promote a member to co-host');
RESET ROLE;

SELECT is((SELECT "Role" FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
              AND "LeftAt" IS NULL),
  'co_host',
  'promoted member becomes Role co_host → publish=true'
);
SELECT is((SELECT count(*) FROM public.live_room_members
            WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
              AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
              AND "LeftAt" IS NULL),
  1::bigint,
  'co-host promotion keeps exactly one active membership row'
);

-- Non-member: no membership row → no publish (livekit mayPublish=false).
SELECT is((SELECT count(*) FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000011'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000002'
             AND "LeftAt" IS NULL),
  0::bigint,
  'non-member has no membership row → publish denied'
);

-- Ended room: only the host can end; ended rooms reject speak/chat.
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is(
  public.end_live_room('bbbb0000-0000-0000-0000-000000000011') ->> 'reason',
  'not_authorized',
  'non-host cannot end a room'
);
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is((public.end_live_room('bbbb0000-0000-0000-0000-000000000011') ->> 'ok')::boolean, true,
  'host can end their own room');
RESET ROLE;

SELECT is((SELECT "Status" FROM public.live_audio_rooms WHERE "Id" = 'bbbb0000-0000-0000-0000-000000000011'),
  'ended',
  'room status flips to ended');

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT is(public.request_to_speak('bbbb0000-0000-0000-0000-000000000011') ->> 'reason', 'not_live',
  'ended room: request_to_speak denied (not_live)');
SELECT is(public.send_live_message('bbbb0000-0000-0000-0000-000000000011', 'hi') ->> 'reason', 'not_live',
  'ended room: chat denied (not_live)');
SELECT is((public.join_live_room('bbbb0000-0000-0000-0000-000000000012') ->> 'ok')::boolean, true,
  'listener can join the second live room after a prior membership');
SELECT is((public.request_to_speak('bbbb0000-0000-0000-0000-000000000012') ->> 'ok')::boolean, true,
  'live room: request_to_speak still works (positive control)');
SELECT throws_ok(
  $q$SELECT public.join_live_room('bbbb0000-0000-0000-0000-000000000013'::uuid)$q$,
  'This room is for followers only',
  'non-follower cannot join a followers-only room'
);
SELECT is((SELECT count(*) FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000013'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
             AND "LeftAt" IS NULL),
  0::bigint,
  'denied followers-only join creates no active membership'
);
RESET ROLE;

INSERT INTO public.user_follows (follower_id, following_id)
VALUES ('aaaa0000-0000-0000-0000-000000000001',
        'aaaa0000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;
SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((public.join_live_room('bbbb0000-0000-0000-0000-000000000013'::uuid) ->> 'ok')::boolean, true,
  'follower can join a followers-only room');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((
  public.approve_speaker_request(
    'bbbb0000-0000-0000-0000-000000000012',
    (SELECT id FROM public.live_speaker_requests
     WHERE room_id = 'bbbb0000-0000-0000-0000-000000000012'
       AND user_id = 'aaaa0000-0000-0000-0000-000000000001'
       AND status = 'pending'
     ORDER BY created_at DESC LIMIT 1)
  ) ->> 'ok'
)::boolean, true, 'host can approve a stage request after listener rejoins');
RESET ROLE;
SELECT is((SELECT "Role" FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000012'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
             AND "LeftAt" IS NULL),
  'speaker',
  'approved listener becomes an active speaker');
SELECT is((SELECT count(*) FROM public.live_room_members
           WHERE "RoomId" = 'bbbb0000-0000-0000-0000-000000000012'
             AND "UserId" = 'aaaa0000-0000-0000-0000-000000000001'
             AND "LeftAt" IS NULL),
  1::bigint,
  'stage approval preserves exactly one active membership row'
);

-- ═════════════════════════════════════════════════════════════════════
-- K. STRUCTURAL GUARDS — the protections exist in the authoritative
--    function definitions (regression protection for future edits)
-- ═════════════════════════════════════════════════════════════════════
SELECT ok(
  pg_get_functiondef('rpc_internal.admin_set_role(uuid,text)'::regprocedure) LIKE '%has_admin_permission%',
  'admin RPCs are gated on has_admin_permission'
);
SELECT is(has_function_privilege('authenticated', 'end_stale_rooms(interval)', 'EXECUTE'), false,
  'end_stale_rooms is NOT executable by authenticated (room-DoS hole closed)');
SELECT is(has_function_privilege('service_role', 'end_stale_rooms(interval)', 'EXECUTE'), true,
  'end_stale_rooms is executable by service_role (pg_cron sweeps rooms)');
SELECT ok(
  pg_get_functiondef('rpc_internal.start_live_room(text,text,text,text,text)'::regprocedure) LIKE '%not_creator%',
  'start_live_room is server-side creator-gated (not just UI-hidden)'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.request_withdrawal(numeric,text,text)'::regprocedure) LIKE '%AvailableBalance% >= p_amount%',
  'request_withdrawal debits atomically with a guarded reserve'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.approve_speaker_request(uuid,uuid)'::regprocedure) LIKE '%v_req.room_id <> p_room_id%',
  'approve_speaker_request rejects cross-room request approval'
);
SELECT is((SELECT count(*) FROM pg_constraint c
   JOIN pg_namespace n ON n.oid = c.connamespace
   WHERE n.nspname = 'public'
     AND c.conname IN ('coins_balance_non_negative',
                       'creator_wallets_available_non_negative',
                       'creator_wallets_pending_non_negative')),
  3::bigint,
  'coins/creator_wallets carry non-negative balance CHECKs (Phase 4)'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.request_to_speak(uuid)'::regprocedure) LIKE '%not_live%',
  'request_to_speak guards against non-live rooms'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.send_live_message(uuid,text,text,uuid)'::regprocedure) LIKE '%not_live%',
  'send_live_message guards against non-live rooms'
);
SELECT ok(
  pg_get_functiondef('public.complete_paystack_charge(text,integer)'::regprocedure) LIKE '%amount_mismatch%',
  'complete_paystack_charge contains the amount-mismatch rejection'
);
SELECT ok(
  pg_get_functiondef('public.refund_paystack_charge(text)'::regprocedure) LIKE '%coins_reversed%',
  'refund_paystack_charge reverses the credit (clamped, exactly-once)'
);
SELECT ok(
  pg_get_functiondef('public.record_stripe_coin_purchase(uuid,integer,text)'::regprocedure) LIKE '%already%',
  'record_stripe_coin_purchase contains the per-session idempotency guard'
);
SELECT is(
  (SELECT count(*) FROM pg_class c
   JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relname IN ('coins', 'creator_wallets', 'wallet_transactions',
                       'coin_purchases', 'push_tokens', 'live_room_members')
     AND c.relrowsecurity),
  6::bigint,
  'RLS is enabled on all six sensitive tables'
);

-- Public discovery must return only the fields required by the client.
SELECT ok(
  pg_get_function_result('public.get_live_rooms(text,text,uuid,integer,integer)'::regprocedure) LIKE 'TABLE(%',
  'live room discovery returns an explicit safe column list'
);
SELECT ok(
  position('RecordingMetadata' in pg_get_function_result('public.get_live_rooms(text,text,uuid,integer,integer)'::regprocedure)) = 0,
  'live room discovery does not expose recording metadata'
);
SELECT ok(
  position('BackgroundAudioUrl' in pg_get_function_result('public.get_live_rooms(text,text,uuid,integer,integer)'::regprocedure)) = 0,
  'live room discovery does not expose the background audio source URL'
);

SELECT lives_ok(
  $q$SELECT public.end_stale_rooms(interval '100 years')$q$,
  'stale-room cleanup executes with UUID host IDs'
);

SELECT is(
  has_function_privilege('anon', 'public.end_stale_rooms(interval)', 'EXECUTE'),
  false,
  'anonymous callers cannot invoke stale-room cleanup directly'
);
SELECT is(
  has_function_privilege('authenticated', 'public.end_stale_rooms(interval)', 'EXECUTE'),
  false,
  'authenticated callers cannot invoke stale-room cleanup directly'
);
SELECT is(
  has_function_privilege('service_role', 'public.end_stale_rooms(interval)', 'EXECUTE'),
  true,
  'trusted backend can invoke stale-room cleanup'
);


-- Trending-search suggestions only expose queries with sufficient aggregate volume.
INSERT INTO public.search_trends (query, search_count, first_seen_at, last_searched_at)
VALUES
  ('ecocast-privacy-low-probe', 30, now(), now()),
  ('ecocast-privacy-high-probe', 3, now(), now())
ON CONFLICT (query) DO UPDATE
SET search_count = EXCLUDED.search_count,
    first_seen_at = EXCLUDED.first_seen_at,
    last_searched_at = EXCLUDED.last_searched_at;

INSERT INTO public.search_history(user_id,query,created_at)
VALUES ('aaaa0000-0000-0000-0000-000000000001','ecocast-privacy-low-probe',now()),
       ('aaaa0000-0000-0000-0000-000000000001','ecocast-privacy-high-probe',now()),
       ('aaaa0000-0000-0000-0000-000000000002','ecocast-privacy-high-probe',now()),
       ('aaaa0000-0000-0000-0000-000000000003','ecocast-privacy-high-probe',now());
SELECT is(
  (SELECT count(*) FROM public.get_trending_searches(25)
   WHERE query = 'ecocast-privacy-low-probe'),
  0::bigint,
  'low-volume search terms are not exposed as public trending suggestions'
);
SELECT is(
  (SELECT search_count FROM public.get_trending_searches(25)
   WHERE query = 'ecocast-privacy-high-probe'),
  3::bigint,
  'search terms are exposed only after three distinct accounts search for them'
);

SELECT is((SELECT count(*) FROM public.get_recommendations(-1)), 0::bigint,
  'negative recommendation page sizes produce an empty result');
SELECT ok((SELECT count(*) FROM public.get_recommendations(NULL)) <= 12,
  'explicitly null recommendation limit retains the default page size');
SELECT ok((SELECT count(*) FROM public.get_recommendations(2147483647)) <= 100,
  'recommendation page size is bounded');
SELECT * FROM finish();
ROLLBACK;

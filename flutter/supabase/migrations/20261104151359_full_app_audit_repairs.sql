-- Exact SQL captured from the migration recorded in production Supabase.
-- Canonical version: 20261104151359; recorded name: full_app_audit_repairs.
-- EcoCast production-audit repairs.
-- This migration is committed to the feature branch only. It has NOT been
-- applied to any Supabase project.

-- Discover must rank creators by account follows, not podcast-level followers.
CREATE OR REPLACE FUNCTION public.get_popular_creators(p_limit integer DEFAULT 12)
RETURNS TABLE(
  user_id uuid,
  full_name text,
  username text,
  avatar_url text,
  is_verified boolean,
  podcast_count bigint,
  total_plays bigint,
  followers bigint,
  likes bigint,
  last_activity timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  WITH creator_stats AS (
    SELECT
      p."CreatorId" AS creator_id,
      count(DISTINCT p."Id")::bigint AS podcast_count,
      coalesce(sum(p."TotalPlays"), 0)::bigint AS total_plays
    FROM public.podcasts p
    WHERE p."Status" = 'published'
    GROUP BY p."CreatorId"
  ),
  creator_followers AS (
    SELECT f.following_id AS creator_id, count(*)::bigint AS followers
    FROM public.user_follows f
    GROUP BY f.following_id
  ),
  creator_likes AS (
    SELECT p."CreatorId" AS creator_id, count(l.id)::bigint AS likes
    FROM public.likes l
    JOIN public.podcasts p ON p."Id" = l.content_id
    WHERE l.content_type = 'podcast'
      AND p."Status" = 'published'
    GROUP BY p."CreatorId"
  )
  SELECT
    u.id,
    coalesce(nullif(btrim(p.display_name), ''), u.full_name, ''),
    coalesce(p.username, u.username, ''),
    coalesce(p.avatar_url, u.avatar_url, ''),
    coalesce(cp.is_verified, false),
    cs.podcast_count,
    cs.total_plays,
    coalesce(cf.followers, 0),
    coalesce(cl.likes, 0),
    (SELECT max(e."PublishedAt")
       FROM public.episodes e
       JOIN public.podcasts pp ON pp."Id" = e."PodcastId"
      WHERE pp."CreatorId" = u.id)
  FROM public.users u
  JOIN creator_stats cs ON cs.creator_id = u.id
  LEFT JOIN public.profiles p ON p.id = u.id
  LEFT JOIN creator_followers cf ON cf.creator_id = u.id
  LEFT JOIN creator_likes cl ON cl.creator_id = u.id
  LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
  WHERE u.role = 'creator'
  ORDER BY coalesce(cf.followers, 0) DESC, cs.total_plays DESC, cs.podcast_count DESC
  LIMIT least(greatest(coalesce(p_limit, 12), 1), 50);
$$;

-- A new creator application must begin as a draft. The RPC owns the transition
-- to submitted after it verifies all required, versioned legal acceptances.
ALTER TABLE public.creator_applications
  ALTER COLUMN status SET DEFAULT 'draft';

CREATE OR REPLACE FUNCTION public.prevent_creator_application_self_review()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  trusted_admin boolean;
  trusted_moderator boolean;
BEGIN
  trusted_admin :=
    coalesce(auth.role() = 'service_role', false)
    OR current_user IN ('postgres', 'service_role', 'supabase_admin')
    OR coalesce(public.is_admin(), false)
    OR coalesce(public.has_admin_permission('admin'), false);
  trusted_moderator := coalesce(public.has_admin_permission('moderator'), false);

  IF trusted_admin THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.user_id IS DISTINCT FROM auth.uid()
       OR NEW.status <> 'draft'
       OR NEW.verification_status NOT IN ('pending', 'submitted')
       OR NEW.reviewed_by IS NOT NULL
       OR NEW.verification_reviewed_by IS NOT NULL
       OR NEW.reviewed_at IS NOT NULL
       OR NEW.verification_reviewed_at IS NOT NULL
       OR NEW.rejection_reason IS NOT NULL THEN
      RAISE EXCEPTION 'Creator applications must be created as drafts; submit them through the submission RPC.';
    END IF;
  ELSE
    IF NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'Creator application ownership cannot change.';
    END IF;

    IF trusted_moderator THEN
      IF NEW.id IS DISTINCT FROM OLD.id
         OR NEW.legal_name IS DISTINCT FROM OLD.legal_name
         OR NEW.display_name IS DISTINCT FROM OLD.display_name
         OR NEW.category IS DISTINCT FROM OLD.category
         OR NEW.bio IS DISTINCT FROM OLD.bio
         OR NEW.website_url IS DISTINCT FROM OLD.website_url
         OR NEW.social_links IS DISTINCT FROM OLD.social_links
         OR NEW.creator_agreement_accepted IS DISTINCT FROM OLD.creator_agreement_accepted
         OR NEW.creator_agreement_version IS DISTINCT FROM OLD.creator_agreement_version
         OR NEW.creator_agreement_accepted_at IS DISTINCT FROM OLD.creator_agreement_accepted_at
         OR NEW.tos_accepted IS DISTINCT FROM OLD.tos_accepted
         OR NEW.tos_version IS DISTINCT FROM OLD.tos_version
         OR NEW.tos_accepted_at IS DISTINCT FROM OLD.tos_accepted_at
         OR NEW.privacy_policy_accepted IS DISTINCT FROM OLD.privacy_policy_accepted
         OR NEW.privacy_policy_version IS DISTINCT FROM OLD.privacy_policy_version
         OR NEW.privacy_policy_accepted_at IS DISTINCT FROM OLD.privacy_policy_accepted_at
         OR NEW.verification_document_type IS DISTINCT FROM OLD.verification_document_type
         OR NEW.verification_document_url IS DISTINCT FROM OLD.verification_document_url
         OR NEW.verification_submitted_at IS DISTINCT FROM OLD.verification_submitted_at
         OR NEW.application_id IS DISTINCT FROM OLD.application_id
         OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Moderators may review applications but cannot edit applicant-submitted information.';
      END IF;
      IF NEW.status IS DISTINCT FROM OLD.status
         AND NEW.status NOT IN ('under_review', 'approved', 'rejected', 'requires_changes') THEN
        RAISE EXCEPTION 'Invalid moderator application review transition.';
      END IF;
      IF NEW.verification_status IS DISTINCT FROM OLD.verification_status
         AND NEW.verification_status NOT IN ('approved', 'rejected', 'expired') THEN
        RAISE EXCEPTION 'Invalid moderator verification review transition.';
      END IF;
      IF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by
         AND NEW.reviewed_by IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Review actor must be the authenticated moderator.';
      END IF;
      IF NEW.verification_reviewed_by IS DISTINCT FROM OLD.verification_reviewed_by
         AND NEW.verification_reviewed_by IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Verification review actor must be the authenticated moderator.';
      END IF;
    ELSE
      IF NEW.status IS DISTINCT FROM OLD.status
         AND NEW.status NOT IN ('draft', 'submitted') THEN
        RAISE EXCEPTION 'Only authorized reviewers can review creator applications.';
      END IF;
      IF NEW.verification_status IS DISTINCT FROM OLD.verification_status
         AND NEW.verification_status NOT IN ('pending', 'submitted') THEN
        RAISE EXCEPTION 'Only authorized reviewers can review creator verification.';
      END IF;
      IF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by
         OR NEW.verification_reviewed_by IS DISTINCT FROM OLD.verification_reviewed_by
         OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at
         OR NEW.verification_reviewed_at IS DISTINCT FROM OLD.verification_reviewed_at
         OR NEW.rejection_reason IS DISTINCT FROM OLD.rejection_reason
         OR NEW.verification_notes IS DISTINCT FROM OLD.verification_notes THEN
        RAISE EXCEPTION 'Only authorized reviewers can record review details.';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP POLICY IF EXISTS "Moderators can view creator applications" ON public.creator_applications;
CREATE POLICY "Moderators can view creator applications"
  ON public.creator_applications FOR SELECT TO authenticated
  USING (public.has_admin_permission('moderator'));

DROP POLICY IF EXISTS "Moderators can review creator applications" ON public.creator_applications;
CREATE POLICY "Moderators can review creator applications"
  ON public.creator_applications FOR UPDATE TO authenticated
  USING (public.has_admin_permission('moderator'))
  WITH CHECK (public.has_admin_permission('moderator'));

-- Serialize webhook deliveries by locking the purchase row before inspecting
-- or changing its state. A concurrent duplicate waits, then observes the
-- completed/refunded state and exits without a second balance mutation.
CREATE OR REPLACE FUNCTION public.complete_paystack_charge(
  p_reference text,
  p_amount_cents integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_reference IS NULL OR p_reference = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_reference');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_reference
  FOR UPDATE;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.provider <> 'paystack' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_mismatch');
  END IF;
  IF v_purchase.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;
  IF p_amount_cents IS NOT NULL AND p_amount_cents > 0
     AND v_purchase.amount_cents > 0
     AND p_amount_cents <> v_purchase.amount_cents THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'amount_mismatch');
  END IF;

  INSERT INTO public.coins (
    "Id","UserId","Balance","Diamonds","TotalPurchased","TotalSpent",
    "Currency","LastUpdatedAt","CreatedAt","UpdatedAt"
  )
  VALUES (gen_random_uuid(),v_purchase.user_id,0,0,0,0,'USD',now(),now(),now())
  ON CONFLICT ("UserId") DO NOTHING;

  SELECT "Id" INTO v_coins_id
  FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + v_purchase.coin_amount,
      "TotalPurchased" = "TotalPurchased" + v_purchase.coin_amount,
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'completed'
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,v_purchase.user_id,'topUp',
    v_purchase.coin_amount,'paystack:' || p_reference,'completed',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins', v_purchase.coin_amount);
END;
$$;

CREATE OR REPLACE FUNCTION public.refund_paystack_charge(p_reference text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_reference IS NULL OR p_reference = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_reference');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_reference
  FOR UPDATE;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.provider <> 'paystack' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_mismatch');
  END IF;
  IF v_purchase.status <> 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  SELECT "Id" INTO v_coins_id
  FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = greatest("Balance" - v_purchase.coin_amount, 0),
      "TotalPurchased" = greatest("TotalPurchased" - v_purchase.coin_amount, 0),
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'refunded', refunded_at = now()
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,v_purchase.user_id,'refund',
    v_purchase.coin_amount,'refund:' || p_reference,'refunded',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins_reversed', v_purchase.coin_amount);
END;
$$;

CREATE OR REPLACE FUNCTION public.record_stripe_coin_purchase(
  p_user_id uuid,
  p_coin_amount integer,
  p_stripe_session text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_user_id IS NULL OR p_stripe_session IS NULL OR p_stripe_session = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_arguments');
  END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  INSERT INTO public.coin_purchases (user_id,session_id,coin_amount,provider,status,created_at)
  VALUES (p_user_id,p_stripe_session,p_coin_amount,'stripe','pending',now())
  ON CONFLICT (session_id) DO NOTHING;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_stripe_session
  FOR UPDATE;

  IF v_purchase.provider <> 'stripe'
     OR v_purchase.user_id IS DISTINCT FROM p_user_id
     OR v_purchase.coin_amount IS DISTINCT FROM p_coin_amount THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_conflict');
  END IF;
  IF v_purchase.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  INSERT INTO public.coins (
    "Id","UserId","Balance","Diamonds","TotalPurchased","TotalSpent",
    "Currency","LastUpdatedAt","CreatedAt","UpdatedAt"
  )
  VALUES (gen_random_uuid(),p_user_id,0,0,0,0,'USD',now(),now(),now())
  ON CONFLICT ("UserId") DO NOTHING;

  INSERT INTO public.creator_wallets (
    "Id","CreatorId","AvailableBalance","PendingBalance","LifetimeEarnings",
    "TodayEarnings","WeeklyEarnings","MonthlyEarnings","TotalGifts","CreatedAt","UpdatedAt"
  )
  VALUES (gen_random_uuid(),p_user_id,0,0,0,0,0,0,0,now(),now())
  ON CONFLICT ("CreatorId") DO NOTHING;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = p_user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + p_coin_amount,
      "TotalPurchased" = "TotalPurchased" + p_coin_amount,
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = p_user_id;

  UPDATE public.coin_purchases
  SET status = 'completed'
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,p_user_id,'topUp',p_coin_amount,
    'stripe:' || p_stripe_session,'completed',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins', p_coin_amount);
END;
$$;

CREATE OR REPLACE FUNCTION public.refund_stripe_coin_purchase(p_payment_intent text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_payment_intent IS NULL OR p_payment_intent = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_payment_intent');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE payment_intent = p_payment_intent
  FOR UPDATE;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.provider <> 'stripe' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_mismatch');
  END IF;
  IF v_purchase.status <> 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  SELECT "Id" INTO v_coins_id
  FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = greatest("Balance" - v_purchase.coin_amount, 0),
      "TotalPurchased" = greatest("TotalPurchased" - v_purchase.coin_amount, 0),
      "LastUpdatedAt" = now(), "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'refunded', refunded_at = now()
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions (
    "Id","WalletId","ActorId","TransactionType","Amount","Description",
    "Status","CreatedAt","UpdatedAt"
  )
  VALUES (
    gen_random_uuid(),v_coins_id,v_purchase.user_id,'refund',
    v_purchase.coin_amount,'refund:' || v_purchase.session_id,'refunded',now(),now()
  );

  RETURN jsonb_build_object('ok', true, 'coins_reversed', v_purchase.coin_amount);
END;
$$;

REVOKE ALL ON FUNCTION public.complete_paystack_charge(text, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.refund_paystack_charge(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_stripe_coin_purchase(uuid, integer, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.refund_stripe_coin_purchase(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_paystack_charge(text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.refund_paystack_charge(text) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_stripe_coin_purchase(uuid, integer, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.refund_stripe_coin_purchase(text) TO service_role;


-- Cover every foreign key identified by the production performance advisor.
-- These indexes support joins and parent-row updates/deletes without changing
-- RLS semantics or application-visible data.
CREATE INDEX IF NOT EXISTS idx_ad_impressions_episode_id
  ON public.ad_impressions (episode_id);
CREATE INDEX IF NOT EXISTS idx_ad_impressions_user_id
  ON public.ad_impressions (user_id);
CREATE INDEX IF NOT EXISTS idx_ad_placements_ad_id
  ON public.ad_placements (ad_id);
CREATE INDEX IF NOT EXISTS idx_community_post_likes_user_id
  ON public.community_post_likes (user_id);
CREATE INDEX IF NOT EXISTS idx_community_post_replies_author_id
  ON public.community_post_replies (author_id);
CREATE INDEX IF NOT EXISTS idx_community_posts_episode_id
  ON public.community_posts (episode_id);
CREATE INDEX IF NOT EXISTS idx_community_posts_room_id
  ON public.community_posts (room_id);
CREATE INDEX IF NOT EXISTS idx_content_reports_reviewed_by
  ON public.content_reports (reviewed_by);
CREATE INDEX IF NOT EXISTS idx_creator_applications_reviewed_by
  ON public.creator_applications (reviewed_by);
CREATE INDEX IF NOT EXISTS idx_creator_applications_verification_reviewed_by
  ON public.creator_applications (verification_reviewed_by);
CREATE INDEX IF NOT EXISTS idx_dmca_notices_processed_by
  ON public.dmca_notices (processed_by);
CREATE INDEX IF NOT EXISTS idx_dmca_notices_restored_by
  ON public.dmca_notices (restored_by);
CREATE INDEX IF NOT EXISTS idx_fan_club_posts_required_tier_id
  ON public.fan_club_posts (required_tier_id);
CREATE INDEX IF NOT EXISTS idx_listening_queue_episode_id
  ON public.listening_queue (episode_id);
CREATE INDEX IF NOT EXISTS idx_live_callin_slots_member_user_id
  ON public.live_callin_slots (member_user_id);
-- Production already had this table when the index was introduced. A fresh
-- database needs its access policies and foreign keys before the index.
CREATE TABLE IF NOT EXISTS public.live_room_shares (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  platform text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.live_room_shares ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.live_room_shares FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.live_room_shares TO authenticated;
GRANT ALL ON public.live_room_shares TO service_role;
DROP POLICY IF EXISTS live_room_shares_select_live ON public.live_room_shares;
CREATE POLICY live_room_shares_select_live ON public.live_room_shares
  FOR SELECT TO authenticated USING (EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_shares.room_id AND r."Status" = 'live'
  ));
DROP POLICY IF EXISTS live_room_shares_insert_self ON public.live_room_shares;
CREATE POLICY live_room_shares_insert_self ON public.live_room_shares
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()) AND EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."Id" = live_room_shares.room_id AND r."Status" = 'live'
  ));
CREATE INDEX IF NOT EXISTS idx_live_room_shares_user_id
  ON public.live_room_shares (user_id);
CREATE INDEX IF NOT EXISTS idx_moderation_queue_assigned_to
  ON public.moderation_queue (assigned_to);
CREATE INDEX IF NOT EXISTS idx_moderation_queue_reviewed_by
  ON public.moderation_queue (reviewed_by);
CREATE INDEX IF NOT EXISTS idx_royalty_reports_submitted_by
  ON public.royalty_reports (submitted_by);
CREATE INDEX IF NOT EXISTS idx_share_events_user_id
  ON public.share_events (user_id);
CREATE INDEX IF NOT EXISTS idx_user_legal_acceptances_document_id
  ON public.user_legal_acceptances (document_id);

-- Reviewers can read private verification uploads through short-lived signed
-- URLs. Applicants retain access only to objects under their own user folder.
DROP POLICY IF EXISTS "Authorized reviewers can read verification documents" ON storage.objects;
CREATE POLICY "Authorized reviewers can read verification documents"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'verification'
    AND (
      public.has_admin_permission('moderator')
      OR public.is_admin()
    )
  );


-- A moderator who approves an application must also be able to activate that
-- approved applicant. Keep the approval prerequisite and the reviewer gate.
CREATE OR REPLACE FUNCTION public.become_creator(target_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_target uuid := target_user_id;
BEGIN
  IF v_target IS NULL THEN
    RAISE EXCEPTION 'A target user is required.';
  END IF;

  IF NOT (
    coalesce(auth.role() = 'service_role', false)
    OR coalesce(public.is_admin(), false)
    OR coalesce(public.has_admin_permission('moderator'), false)
  ) THEN
    RAISE EXCEPTION 'Only authorized moderators or administrators can activate creator accounts.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.creator_applications
    WHERE user_id = v_target AND status = 'approved'
  ) THEN
    RAISE EXCEPTION 'A creator application must be approved before activation.';
  END IF;

  INSERT INTO public.creator_profiles (user_id)
  VALUES (v_target)
  ON CONFLICT (user_id) DO NOTHING;

  UPDATE public.users SET role = 'creator' WHERE id = v_target;

  INSERT INTO public.user_roles ("UserId", "RoleId")
  SELECT v_target, r."Id"
  FROM public.roles r
  WHERE r."Name" = 'Creator'
  ON CONFLICT DO NOTHING;

  RETURN jsonb_build_object('success', true, 'role', 'creator');
END;
$$;

REVOKE ALL ON FUNCTION public.become_creator(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.become_creator(uuid) TO authenticated, service_role;


-- Submission must have a persisted acceptance for every active required legal
-- document, not just the three original creator-form booleans.
CREATE OR REPLACE FUNCTION public.submit_creator_application()
RETURNS public.creator_applications
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_application public.creator_applications;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required to submit a creator application.';
  END IF;

  UPDATE public.creator_applications AS application
  SET status = 'submitted',
      updated_at = pg_catalog.now()
  WHERE application.user_id = v_user_id
    AND application.status = 'draft'
    AND pg_catalog.length(pg_catalog.btrim(application.legal_name)) > 0
    AND pg_catalog.length(pg_catalog.btrim(application.display_name)) > 0
    AND pg_catalog.length(pg_catalog.btrim(application.category)) > 0
    AND application.creator_agreement_accepted
    AND application.tos_accepted
    AND application.privacy_policy_accepted
    AND EXISTS (
      SELECT 1
      FROM public.legal_documents AS document
      JOIN public.user_legal_acceptances AS acceptance
        ON acceptance.document_id = document.document_id
      WHERE acceptance.user_id = v_user_id
        AND document.document_type::text = 'creator_agreement'
        AND document.is_active
        AND document.version = application.creator_agreement_version
    )
    AND EXISTS (
      SELECT 1
      FROM public.legal_documents AS document
      JOIN public.user_legal_acceptances AS acceptance
        ON acceptance.document_id = document.document_id
      WHERE acceptance.user_id = v_user_id
        AND document.document_type::text = 'terms_of_service'
        AND document.is_active
        AND document.version = application.tos_version
    )
    AND EXISTS (
      SELECT 1
      FROM public.legal_documents AS document
      JOIN public.user_legal_acceptances AS acceptance
        ON acceptance.document_id = document.document_id
      WHERE acceptance.user_id = v_user_id
        AND document.document_type::text = 'privacy_policy'
        AND document.is_active
        AND document.version = application.privacy_policy_version
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.legal_documents AS required_document
      WHERE required_document.is_active
        AND required_document.requires_acceptance
        AND NOT EXISTS (
          SELECT 1
          FROM public.user_legal_acceptances AS accepted_document
          WHERE accepted_document.user_id = v_user_id
            AND accepted_document.document_id = required_document.document_id
        )
    )
  RETURNING * INTO v_application;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Complete all required fields and accept every active legal document before submitting.';
  END IF;

  RETURN v_application;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_creator_application() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_creator_application() TO authenticated, service_role;


-- Paystack references are idempotent only when the existing row belongs to
-- the same account and represents the same package and amount.
CREATE OR REPLACE FUNCTION public.record_paystack_charge(
  p_user_id uuid,
  p_coin_amount integer,
  p_reference text,
  p_amount_cents integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
BEGIN
  IF p_user_id IS NULL OR p_reference IS NULL OR p_reference = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_arguments');
  END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0
     OR p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  INSERT INTO public.coin_purchases (
    user_id,session_id,coin_amount,amount_cents,provider,status,created_at
  )
  VALUES (
    p_user_id,p_reference,p_coin_amount,p_amount_cents,'paystack','pending',now()
  )
  ON CONFLICT (session_id) DO NOTHING;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE session_id = p_reference
  FOR UPDATE;

  IF v_purchase.provider <> 'paystack'
     OR v_purchase.user_id IS DISTINCT FROM p_user_id
     OR v_purchase.coin_amount IS DISTINCT FROM p_coin_amount
     OR v_purchase.amount_cents IS DISTINCT FROM p_amount_cents THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'reference_conflict');
  END IF;

  RETURN jsonb_build_object('ok', true, 'already', v_purchase.status <> 'pending');
END;
$$;

REVOKE ALL ON FUNCTION public.record_paystack_charge(uuid, integer, text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_paystack_charge(uuid, integer, text, integer) TO service_role;


-- Close the private/premium metadata gap in the earlier stats RPC. Public
-- access requires both the episode and its parent show to be publicly visible;
-- premium episodes require an active entitlement. Owners and staff can inspect
-- their own unpublished content.
CREATE OR REPLACE FUNCTION public.get_episode_stats(p_episode_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_row public.episodes%ROWTYPE;
  v_creator_id uuid;
  v_show_public boolean := true;
  v_owner_or_admin boolean := false;
  v_likes bigint;
  v_comments bigint;
  v_downloads bigint;
  v_bookmarks bigint;
BEGIN
  SELECT * INTO v_row
  FROM public.episodes
  WHERE "Id" = p_episode_id;

  IF v_row."Id" IS NULL THEN
    RETURN NULL;
  END IF;

  IF v_row."PodcastId" IS NOT NULL THEN
    SELECT p."CreatorId",
           (p."Status" = 'published' AND coalesce(p."IsPublic", false))
      INTO v_creator_id, v_show_public
    FROM public.podcasts p
    WHERE p."Id" = v_row."PodcastId";
  ELSE
    v_creator_id := v_row."CreatorId";
  END IF;

  v_owner_or_admin :=
    auth.uid() IS NOT NULL
    AND (
      auth.uid() = coalesce(v_row."CreatorId", v_creator_id)
      OR coalesce(public.is_admin(auth.uid()), false)
    );

  IF NOT (
    v_owner_or_admin
    OR (
      v_row."IsPublished" = true
      AND v_row."Status" = 'published'
      AND coalesce(v_show_public, false)
      AND (
        NOT coalesce(v_row."IsPremium", false)
        OR coalesce(public.has_active_premium(), false)
      )
    )
  ) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_likes
  FROM public.likes
  WHERE content_type = 'episode' AND content_id = p_episode_id;
  SELECT count(*) INTO v_comments
  FROM public.comments
  WHERE episode_id = p_episode_id;
  SELECT count(*) INTO v_downloads
  FROM public.episode_downloads
  WHERE episode_id = p_episode_id;
  SELECT count(*) INTO v_bookmarks
  FROM public.bookmarks
  WHERE content_type = 'episode' AND content_id = p_episode_id;

  RETURN jsonb_build_object(
    'episode_id', v_row."Id",
    'public_id', v_row."PublicId",
    'title', v_row."Title",
    'plays', v_row."PlayCount",
    'likes', v_likes,
    'comments', v_comments,
    'downloads', v_downloads,
    'bookmarks', v_bookmarks,
    'duration_seconds', extract(epoch from v_row."Duration")::int,
    'published_at', v_row."PublishedAt",
    'status', v_row."Status"
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_episode_stats(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_episode_stats(uuid) TO anon, authenticated;


-- Only count a play when the caller is entitled to listen. This prevents
-- authenticated users from incrementing private, draft, or premium episode
-- counters without owning the content or holding a premium entitlement.
CREATE OR REPLACE FUNCTION public.record_play(
  p_episode_id uuid,
  p_position_seconds integer DEFAULT 0,
  p_duration_seconds integer DEFAULT 0
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_episode public.episodes%ROWTYPE;
  v_podcast_id uuid;
  v_creator_id uuid;
  v_show_public boolean := true;
  v_uid uuid := auth.uid();
  v_owner_or_admin boolean := false;
  v_can_listen boolean := false;
  v_position integer := greatest(coalesce(p_position_seconds, 0), 0);
  v_duration integer := greatest(coalesce(p_duration_seconds, 0), 0);
BEGIN
  SELECT * INTO v_episode
  FROM public.episodes
  WHERE "Id" = p_episode_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'episode_not_found' USING ERRCODE = 'P0002';
  END IF;

  v_podcast_id := v_episode."PodcastId";
  v_creator_id := v_episode."CreatorId";

  IF v_podcast_id IS NOT NULL THEN
    SELECT p."CreatorId",
           (p."Status" = 'published' AND coalesce(p."IsPublic", false))
      INTO v_creator_id, v_show_public
    FROM public.podcasts p
    WHERE p."Id" = v_podcast_id;
  END IF;

  v_owner_or_admin :=
    v_uid IS NOT NULL
    AND (
      v_uid = v_creator_id
      OR coalesce(public.is_admin(v_uid), false)
    );

  v_can_listen := v_owner_or_admin OR (
    v_episode."IsPublished" = true
    AND v_episode."Status" = 'published'
    AND coalesce(v_show_public, false)
    AND (
      NOT coalesce(v_episode."IsPremium", false)
      OR (v_uid IS NOT NULL AND coalesce(public.has_active_premium(), false))
    )
  );

  IF NOT v_can_listen THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;

  UPDATE public.episodes
  SET "PlayCount" = coalesce("PlayCount", 0) + 1,
      "UpdatedAt" = pg_catalog.now()
  WHERE "Id" = p_episode_id;

  IF v_podcast_id IS NOT NULL THEN
    UPDATE public.podcasts
    SET "TotalPlays" = coalesce("TotalPlays", 0) + 1,
        "UpdatedAt" = pg_catalog.now()
    WHERE "Id" = v_podcast_id;
  END IF;

  IF v_uid IS NOT NULL THEN
    INSERT INTO public.listening_history
      (user_id, episode_id, podcast_id, position_seconds, duration_seconds, progress, updated_at)
    VALUES (
      v_uid, p_episode_id, v_podcast_id, v_position, v_duration,
      CASE WHEN v_duration > 0
        THEN least(v_position::double precision / v_duration, 1.0)
        ELSE 0 END,
      pg_catalog.now()
    )
    ON CONFLICT (user_id, episode_id) DO UPDATE SET
      podcast_id = EXCLUDED.podcast_id,
      position_seconds = EXCLUDED.position_seconds,
      duration_seconds = EXCLUDED.duration_seconds,
      progress = EXCLUDED.progress,
      updated_at = pg_catalog.now();
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_play(uuid, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_play(uuid, integer, integer) TO authenticated;


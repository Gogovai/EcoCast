-- ============================================================================
-- EcoCast · Sprint 13 — Admin Panel / Administration System
-- ----------------------------------------------------------------------------
-- Adds a full administration layer:
--   • admin_permissions      – permission matrix (super_admin / admin /
--                              moderator tiers) for fine-grained gating
--   • audit_logs             – immutable, service-role-only action log
--   • platform_announcements – broadcast / system / maintenance / emergency
--   • admin_banners          – CMS banners (promotional content)
--   • Admin RPCs             – dashboard metrics, user management, creator
--                              verification review, moderation queue,
--                              financials + withdrawal review, audit log
-- Every admin RPC is SECURITY DEFINER and gates itself on
-- public.has_admin_permission(...); every mutating call writes an audit row.
-- ============================================================================

-- ── 0. users.status (suspend / ban gate) ────────────────────────────────────
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'active'
  CHECK (status IN ('active', 'suspended', 'banned'));

-- ── 1. Admin permission matrix ──────────────────────────────────────────────
-- Tier model: 'super_admin' (everything incl. role changes + bans),
-- 'admin' (operations), 'moderator' (moderation + reports only).
CREATE TABLE IF NOT EXISTS public.admin_permissions (
  user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  tier text NOT NULL DEFAULT 'moderator'
    CHECK (tier IN ('super_admin', 'admin', 'moderator')),
  granted_by uuid REFERENCES public.users (id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id)
);

ALTER TABLE public.admin_permissions ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.admin_permissions TO service_role;
GRANT ALL ON public.admin_permissions TO service_role;

-- Bootstrap: first admin is only grantable while the matrix is empty.
CREATE OR REPLACE FUNCTION public.bootstrap_admin(p_email text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid;
  v_count int;
BEGIN
  SELECT count(*) INTO v_count FROM public.admin_permissions;
  IF v_count > 0 THEN
    RETURN false;
  END IF;
  SELECT id INTO v_uid FROM public.users
  WHERE lower(email) = lower(trim(p_email)) LIMIT 1;
  IF v_uid IS NULL THEN RETURN false; END IF;
  INSERT INTO public.admin_permissions (user_id, tier)
  VALUES (v_uid, 'super_admin');
  UPDATE public.users SET role = 'admin' WHERE id = v_uid;
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.bootstrap_admin(text) TO service_role;

CREATE OR REPLACE FUNCTION public.has_admin_permission(p_tier text DEFAULT 'moderator')
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.admin_permissions ap
    WHERE ap.user_id = auth.uid()
      AND CASE p_tier
            WHEN 'moderator'   THEN ap.tier IN ('moderator', 'admin', 'super_admin')
            WHEN 'admin'       THEN ap.tier IN ('admin', 'super_admin')
            WHEN 'super_admin' THEN ap.tier = 'super_admin'
            ELSE false
          END
  );
$$;

GRANT EXECUTE ON FUNCTION public.has_admin_permission(text) TO authenticated;

-- Returns the signed-in user's admin tier (NULL when not an admin).
CREATE OR REPLACE FUNCTION public.get_admin_tier()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ap.tier
  FROM public.admin_permissions ap
  WHERE ap.user_id = auth.uid()
  LIMIT 1;
$$;

GRANT EXECUTE ON FUNCTION public.get_admin_tier() TO authenticated;

-- ── 2. audit_logs (immutable; service-role write, super-admin read) ─────────
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_id uuid REFERENCES public.users (id) ON DELETE SET NULL,
  action text NOT NULL,
  entity_type text,
  entity_id text,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS audit_logs_actor_idx
  ON public.audit_logs (actor_id, created_at DESC);
CREATE INDEX IF NOT EXISTS audit_logs_entity_idx
  ON public.audit_logs (entity_type, entity_id);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.audit_logs TO service_role;
GRANT ALL ON public.audit_logs TO service_role;

CREATE OR REPLACE FUNCTION public.log_admin_action(
  p_action text,
  p_entity_type text DEFAULT NULL,
  p_entity_id text DEFAULT NULL,
  p_details jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, details)
  VALUES (auth.uid(), p_action, p_entity_type, p_entity_id, p_details);
END;
$$;

GRANT EXECUTE ON FUNCTION public.log_admin_action(text, text, text, jsonb)
  TO service_role;

-- ── 3. Dashboard metrics ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_admin_dashboard_metrics()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_dau int;
  v_new_users int;
  v_creators int;
  v_podcasts int;
  v_episodes int;
  v_live_now int;
  v_revenue numeric;
  v_pending_withdrawals int;
  v_open_reports int;
  v_growth jsonb;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  SELECT count(DISTINCT user_id) INTO v_dau
  FROM public.listening_history
  WHERE updated_at >= now() - interval '24 hours';

  SELECT count(*) INTO v_new_users
  FROM public.users WHERE created_at >= now() - interval '7 days';

  SELECT count(*) INTO v_creators FROM public.users
  WHERE role = 'creator';

  SELECT count(*) INTO v_podcasts FROM public.podcasts
  WHERE "Status" = 'published';

  SELECT count(*) INTO v_episodes FROM public.episodes;

  SELECT count(*) INTO v_live_now FROM public.live_audio_rooms
  WHERE "Status" = 'live';

  SELECT COALESCE(sum("Amount"), 0) INTO v_revenue FROM public.platform_revenue;

  SELECT count(*) INTO v_pending_withdrawals FROM public.withdrawals
  WHERE "Status" = 'Pending';

  SELECT count(*) INTO v_open_reports FROM public.comment_reports
  WHERE status = 'open';

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_growth
  FROM (
    SELECT d::date AS day, count(u.id) AS new_users
    FROM generate_series(
      current_date - interval '13 days', current_date, interval '1 day'
    ) d
    LEFT JOIN public.users u ON u.created_at::date = d::date
    GROUP BY d::date
    ORDER BY d::date
  ) t;

  RETURN jsonb_build_object(
    'dau', v_dau,
    'new_users_7d', v_new_users,
    'creators', v_creators,
    'podcasts', v_podcasts,
    'episodes', v_episodes,
    'live_now', v_live_now,
    'revenue', v_revenue,
    'pending_withdrawals', v_pending_withdrawals,
    'open_reports', v_open_reports,
    'growth', v_growth
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_admin_dashboard_metrics() TO authenticated;

-- ── 4. User management ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.search_admin_users(
  p_query text DEFAULT '',
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows jsonb;
  v_total int;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  SELECT count(*) INTO v_total FROM public.users u
  WHERE p_query = ''
     OR u.email ILIKE '%' || p_query || '%'
     OR u.username ILIKE '%' || p_query || '%'
     OR u.full_name ILIKE '%' || p_query || '%';

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT u.id, u.email, u.username, u.full_name, u.avatar_url, u.role,
           u.status, u.created_at,
           coalesce(cp.is_verified, false) AS is_verified,
           coalesce((
             SELECT count(*) FROM public.user_follows f
             WHERE f.following_id = u.id
           ), 0) AS followers,
           ap.tier AS admin_tier
    FROM public.users u
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    LEFT JOIN public.admin_permissions ap ON ap.user_id = u.id
    WHERE p_query = ''
       OR u.email ILIKE '%' || p_query || '%'
       OR u.username ILIKE '%' || p_query || '%'
       OR u.full_name ILIKE '%' || p_query || '%'
    ORDER BY u.created_at DESC
    LIMIT p_limit OFFSET p_offset
  ) t;

  RETURN jsonb_build_object('rows', v_rows, 'total', v_total);
END;
$$;

GRANT EXECUTE ON FUNCTION public.search_admin_users(text, integer, integer)
  TO authenticated;

-- Change app role (listener / creator). Admin tiers go through
-- admin_set_tier so the permission matrix stays consistent.
CREATE OR REPLACE FUNCTION public.admin_set_role(
  p_user_id uuid,
  p_role text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF p_role NOT IN ('listener', 'creator') THEN
    RAISE EXCEPTION 'invalid role';
  END IF;
  IF p_user_id = auth.uid() AND p_role = 'listener' THEN
    RAISE EXCEPTION 'cannot demote self';
  END IF;

  UPDATE public.users SET role = p_role WHERE id = p_user_id;
  PERFORM public.log_admin_action(
    'user.set_role', 'user', p_user_id::text,
    jsonb_build_object('role', p_role)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_set_role(uuid, text) TO authenticated;

-- Suspend / ban / restore. Super-admin only.
CREATE OR REPLACE FUNCTION public.admin_set_user_status(
  p_user_id uuid,
  p_status text,
  p_reason text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('super_admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF p_status NOT IN ('active', 'suspended', 'banned') THEN
    RAISE EXCEPTION 'invalid status';
  END IF;
  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'cannot moderate self';
  END IF;

  UPDATE public.users SET status = p_status WHERE id = p_user_id;
  PERFORM public.log_admin_action(
    'user.set_status', 'user', p_user_id::text,
    jsonb_build_object('status', p_status, 'reason', p_reason)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_set_user_status(uuid, text, text)
  TO authenticated;

-- Grant / revoke an admin tier.
CREATE OR REPLACE FUNCTION public.admin_set_tier(
  p_user_id uuid,
  p_tier text DEFAULT NULL -- NULL revokes
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('super_admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'cannot modify own tier';
  END IF;

  IF p_tier IS NULL THEN
    DELETE FROM public.admin_permissions WHERE user_id = p_user_id;
    UPDATE public.users SET role = 'listener'
    WHERE id = p_user_id AND role IN ('admin', 'moderator');
  ELSE
    IF p_tier NOT IN ('moderator', 'admin', 'super_admin') THEN
      RAISE EXCEPTION 'invalid tier';
    END IF;
    INSERT INTO public.admin_permissions (user_id, tier, granted_by)
    VALUES (p_user_id, p_tier, auth.uid())
    ON CONFLICT (user_id) DO UPDATE SET tier = EXCLUDED.tier,
      granted_by = EXCLUDED.granted_by;
    UPDATE public.users SET role =
      CASE p_tier WHEN 'super_admin' THEN 'admin'
                  WHEN 'admin' THEN 'admin'
                  ELSE 'moderator' END
    WHERE id = p_user_id;
  END IF;

  PERFORM public.log_admin_action(
    'admin.tier', 'user', p_user_id::text,
    jsonb_build_object('tier', p_tier)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_set_tier(uuid, text) TO authenticated;

-- ── 4b. Verification queue (server-filtered) ──────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_verification_queue(
  p_limit integer DEFAULT 100,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows jsonb;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT u.id, u.email, u.username, u.full_name, u.avatar_url, u.role,
           u.status, u.created_at,
           coalesce(cp.is_verified, false) AS is_verified,
           coalesce((
             SELECT count(*) FROM public.user_follows f
             WHERE f.following_id = u.id
           ), 0) AS followers,
           ap.tier AS admin_tier
    FROM public.users u
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    LEFT JOIN public.admin_permissions ap ON ap.user_id = u.id
    JOIN public.creator_verification_submissions vs
      ON vs.user_id = u.id
    WHERE vs.status = 'pending'
    ORDER BY vs.created_at ASC
    LIMIT p_limit OFFSET p_offset
  ) t;
  RETURN v_rows;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_verification_queue(integer, integer)
  TO authenticated;

-- ── 5. Creator verification review ─────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_review_verification(
  p_user_id uuid,
  p_approve boolean,
  p_note text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  UPDATE public.creator_verification_submissions
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      review_note = p_note,
      reviewed_at = now()
  WHERE user_id = p_user_id;

  IF p_approve THEN
    UPDATE public.creator_profiles SET is_verified = true
    WHERE user_id = p_user_id;
    UPDATE public.users SET role = 'creator' WHERE id = p_user_id;
  ELSE
    UPDATE public.creator_profiles SET is_verified = false
    WHERE user_id = p_user_id;
  END IF;

  PERFORM public.log_admin_action(
    'creator.verify', 'user', p_user_id::text,
    jsonb_build_object('approved', p_approve, 'note', p_note)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_review_verification(uuid, boolean, text)
  TO authenticated;

-- ── 6. Moderation queue (comments + user reports) ──────────────────────────
-- user_reports gets a moderation status so admins can resolve / dismiss.
ALTER TABLE public.user_reports
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'open'
  CHECK (status IN ('open', 'resolved', 'dismissed'));
CREATE INDEX IF NOT EXISTS user_reports_status_idx
  ON public.user_reports (status, created_at);
CREATE OR REPLACE FUNCTION public.get_moderation_queue(
  p_status text DEFAULT 'open',
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_comment_reports jsonb;
  v_user_reports jsonb;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_comment_reports
  FROM (
    SELECT cr.id, 'comment' AS kind, cr.content_type, cr.content_id,
           cr.reason, cr.status, cr.created_at,
           reporter.display_name AS reporter_name,
           author.display_name AS author_name,
           coalesce(c.body, rm."Message") AS content_preview
    FROM public.comment_reports cr
    LEFT JOIN public.users reporter ON reporter.id = cr.reporter_id
    LEFT JOIN public.users author ON author.id = cr.author_id
    LEFT JOIN public.comments c ON c.id::text = cr.content_id
      AND cr.content_type = 'episode'
    LEFT JOIN public.live_room_messages rm ON rm."Id"::text = cr.content_id
      AND cr.content_type = 'live'
    WHERE cr.status = p_status
    ORDER BY cr.created_at DESC
    LIMIT p_limit OFFSET p_offset
  ) t;

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_user_reports
  FROM (
    SELECT ur.id, 'user' AS kind, ur.reason, ur.created_at,
           reporter.display_name AS reporter_name,
           reported.display_name AS reported_name,
           reported.username AS reported_username,
           reported.role AS reported_role
    FROM public.user_reports ur
    LEFT JOIN public.users reporter ON reporter.id = ur.reporter_id
    LEFT JOIN public.users reported ON reported.id = ur.reported_id
    ORDER BY ur.created_at DESC
    LIMIT p_limit OFFSET p_offset
  ) t;

  RETURN jsonb_build_object('comment_reports', v_comment_reports,
                            'user_reports', v_user_reports);
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_moderation_queue(text, integer, integer)
  TO authenticated;

-- Resolve a report. p_action: 'resolve' (keep content), 'remove' (delete
-- content + resolve), 'dismiss' (no action). Moderator tier.
CREATE OR REPLACE FUNCTION public.admin_resolve_report(
  p_report_id uuid,
  p_kind text,
  p_action text,
  p_note text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_content_type text;
  v_content_id text;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF p_action NOT IN ('resolve', 'remove', 'dismiss') THEN
    RAISE EXCEPTION 'invalid action';
  END IF;

  IF p_kind = 'comment' THEN
    SELECT content_type, content_id
      INTO v_content_type, v_content_id
    FROM public.comment_reports WHERE id = p_report_id;
    IF NOT FOUND THEN RETURN false; END IF;

    UPDATE public.comment_reports SET status = 'resolved'
    WHERE id = p_report_id;

    IF p_action = 'remove' AND v_content_type = 'episode' THEN
      DELETE FROM public.comments WHERE id::text = v_content_id;
    ELSIF p_action = 'remove' AND v_content_type = 'live' THEN
      DELETE FROM public.live_room_messages WHERE "Id"::text = v_content_id;
    END IF;
  ELSIF p_kind = 'user' THEN
    UPDATE public.user_reports SET status = 'resolved'
    WHERE id = p_report_id;
  END IF;

  PERFORM public.log_admin_action(
    'moderation.' || p_action, p_kind, p_report_id::text,
    jsonb_build_object('note', p_note)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_resolve_report(uuid, text, text, text)
  TO authenticated;

-- ── 7. Financial administration ─────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_admin_financials()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_gross numeric;
  v_coin_sales numeric;
  v_gift_volume numeric;
  v_platform_cut numeric;
  v_withdrawals jsonb;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  SELECT COALESCE(sum("Amount"), 0) INTO v_gross
  FROM public.platform_revenue;

  SELECT COALESCE(sum(amount_cents) / 100.0, 0) INTO v_coin_sales
  FROM public.coin_purchases WHERE status = 'completed';

  SELECT COALESCE(sum("CoinCost"), 0) INTO v_gift_volume
  FROM public.gift_transactions WHERE "Status" = 'completed';

  SELECT COALESCE(sum("Amount"), 0) INTO v_platform_cut
  FROM public.platform_revenue WHERE "SourceType" = 'commission';

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_withdrawals
  FROM (
    SELECT w."Id", w."Amount", w."Status", w."CreatedAt",
           u.email AS creator_email, u.username AS creator_username,
           w."Note", w."ReviewNote"
    FROM public.withdrawals w
    LEFT JOIN public.users u ON u.id = w."CreatorId"
    ORDER BY w."CreatedAt" DESC
    LIMIT 100
  ) t;

  RETURN jsonb_build_object(
    'gross_revenue', v_gross,
    'coin_sales', v_coin_sales,
    'gift_volume', v_gift_volume,
    'platform_cut', v_platform_cut,
    'withdrawals', v_withdrawals
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_admin_financials() TO authenticated;

-- Withdrawal review (wraps the existing approve/reject + audits).
CREATE OR REPLACE FUNCTION public.admin_review_withdrawal(
  p_withdrawal_id uuid,
  p_approve boolean,
  p_note text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  IF p_approve THEN
    PERFORM public.approve_withdrawal(p_withdrawal_id, p_note);
  ELSE
    PERFORM public.reject_withdrawal(p_withdrawal_id, p_note);
  END IF;

  PERFORM public.log_admin_action(
    'finance.withdrawal', 'withdrawal', p_withdrawal_id::text,
    jsonb_build_object('approved', p_approve, 'note', p_note)
  );
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_review_withdrawal(uuid, boolean, text)
  TO authenticated;

-- ── 8. Broadcast & notifications ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.platform_announcements (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL,
  body text NOT NULL,
  type text NOT NULL DEFAULT 'announcement'
    CHECK (type IN ('announcement', 'system', 'maintenance', 'emergency')),
  audience text NOT NULL DEFAULT 'all'
    CHECK (audience IN ('all', 'creators', 'listeners')),
  active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.users (id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS announcements_active_idx
  ON public.platform_announcements (active, created_at DESC);

ALTER TABLE public.platform_announcements ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "announcements_read_all" ON public.platform_announcements;
CREATE POLICY "announcements_read_all" ON public.platform_announcements
  FOR SELECT USING (true);
GRANT SELECT ON public.platform_announcements TO anon, authenticated;
GRANT ALL ON public.platform_announcements TO service_role;

CREATE OR REPLACE FUNCTION public.admin_create_announcement(
  p_title text,
  p_body text,
  p_type text DEFAULT 'announcement',
  p_audience text DEFAULT 'all'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  INSERT INTO public.platform_announcements (title, body, type, audience, created_by)
  VALUES (p_title, p_body, p_type, p_audience, auth.uid())
  RETURNING id INTO v_id;

  PERFORM public.log_admin_action(
    'broadcast.announcement', 'announcement', v_id::text,
    jsonb_build_object('type', p_type, 'audience', p_audience)
  );
  RETURN v_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_create_announcement(text, text, text, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_list_announcements()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows jsonb;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT id, title, body, type, audience, active, created_at
    FROM public.platform_announcements
    ORDER BY created_at DESC LIMIT 100
  ) t;
  RETURN v_rows;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_list_announcements() TO authenticated;

-- ── 9. CMS banners ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.admin_banners (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL,
  subtitle text,
  image_url text,
  link_route text,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES public.users (id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.admin_banners ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "banners_read_all" ON public.admin_banners;
CREATE POLICY "banners_read_all" ON public.admin_banners
  FOR SELECT USING (true);
GRANT SELECT ON public.admin_banners TO anon, authenticated;
GRANT ALL ON public.admin_banners TO service_role;

CREATE OR REPLACE FUNCTION public.admin_list_banners()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows jsonb;
BEGIN
  IF NOT public.has_admin_permission('moderator') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT id, title, subtitle, image_url, link_route, active, sort_order, created_at
    FROM public.admin_banners
    ORDER BY sort_order ASC, created_at DESC
  ) t;
  RETURN v_rows;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_list_banners() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_save_banner(
  p_id uuid DEFAULT NULL,
  p_title text DEFAULT '',
  p_subtitle text DEFAULT NULL,
  p_image_url text DEFAULT NULL,
  p_link_route text DEFAULT NULL,
  p_active boolean DEFAULT true,
  p_sort_order integer DEFAULT 0
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;

  IF p_id IS NULL THEN
    INSERT INTO public.admin_banners
      (title, subtitle, image_url, link_route, active, sort_order, created_by)
    VALUES (p_title, p_subtitle, p_image_url, p_link_route, p_active,
            p_sort_order, auth.uid())
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.admin_banners SET
      title = p_title, subtitle = p_subtitle, image_url = p_image_url,
      link_route = p_link_route, active = p_active, sort_order = p_sort_order
    WHERE id = p_id;
    v_id := p_id;
  END IF;

  PERFORM public.log_admin_action(
    'cms.banner', 'banner', v_id::text,
    jsonb_build_object('title', p_title, 'active', p_active)
  );
  RETURN v_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_save_banner(uuid, text, text, text, text, boolean, integer)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_delete_banner(p_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_admin_permission('admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  DELETE FROM public.admin_banners WHERE id = p_id;
  PERFORM public.log_admin_action('cms.banner.delete', 'banner', p_id::text);
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_delete_banner(uuid) TO authenticated;

-- ── 10. Audit log read ──────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_audit_logs(
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows jsonb;
BEGIN
  IF NOT public.has_admin_permission('super_admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT al.id, al.action, al.entity_type, al.entity_id, al.details,
           al.created_at, u.email AS actor_email
    FROM public.audit_logs al
    LEFT JOIN public.users u ON u.id = al.actor_id
    ORDER BY al.created_at DESC
    LIMIT p_limit OFFSET p_offset
  ) t;
  RETURN v_rows;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_audit_logs(integer, integer) TO authenticated;

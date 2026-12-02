-- Preserve the established defaults and grants while bounding each page.
CREATE OR REPLACE FUNCTION public.admin_verification_queue(p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    LIMIT least(100, greatest(0, coalesce(p_limit, 100))) OFFSET least(1000000, greatest(0, coalesce(p_offset, 0)))
  ) t;
  RETURN v_rows;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_audit_logs(p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    LIMIT least(100, greatest(0, coalesce(p_limit, 50))) OFFSET least(1000000, greatest(0, coalesce(p_offset, 0)))
  ) t;
  RETURN v_rows;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_moderation_queue(p_status text DEFAULT 'open'::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
           coalesce(nullif(reporter.full_name, ''), reporter.username) AS reporter_name,
           coalesce(nullif(author.full_name, ''), author.username) AS author_name,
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
    LIMIT least(100, greatest(0, coalesce(p_limit, 50))) OFFSET least(1000000, greatest(0, coalesce(p_offset, 0)))
  ) t;

  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_user_reports
  FROM (
    SELECT ur.id, 'user' AS kind, ur.reason, ur.created_at,
           coalesce(nullif(reporter.full_name, ''), reporter.username) AS reporter_name,
           coalesce(nullif(reported.full_name, ''), reported.username) AS reported_name,
           reported.username AS reported_username,
           reported.role AS reported_role
    FROM public.user_reports ur
    LEFT JOIN public.users reporter ON reporter.id = ur.reporter_id
    LEFT JOIN public.users reported ON reported.id = ur.reported_id
    ORDER BY ur.created_at DESC
    LIMIT least(100, greatest(0, coalesce(p_limit, 50))) OFFSET least(1000000, greatest(0, coalesce(p_offset, 0)))
  ) t;

  RETURN jsonb_build_object('comment_reports', v_comment_reports,
                            'user_reports', v_user_reports);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_recommendations(p_limit integer DEFAULT 12)
 RETURNS SETOF public.podcasts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN QUERY
      SELECT (jsonb_populate_record(NULL::public.podcasts, to_jsonb(pub) - 'OwnerName' - 'OwnerEmail')).* FROM public.podcasts pub
      WHERE "Status" = 'published' AND "IsPublic" = true
      ORDER BY "TotalPlays" DESC
      LIMIT least(100, greatest(0, coalesce(p_limit, 12)));
    RETURN;
  END IF;

  RETURN QUERY
  WITH my_categories AS (
    SELECT p."Category" AS cat
    FROM public.listening_history lh
    JOIN public.podcasts p ON p."Id" = lh.podcast_id
    WHERE lh.user_id = v_uid
    UNION
    SELECT p."Category"
    FROM public.podcast_follows pf
    JOIN public.podcasts p ON p."Id" = pf.podcast_id
    WHERE pf.user_id = v_uid
    UNION
    SELECT p."Category"
    FROM public.bookmarks b
    JOIN public.podcasts p ON p."Id" = b.content_id
    WHERE b.user_id = v_uid AND b.content_type = 'podcast'
    UNION
    SELECT p."Category"
    FROM public.likes l
    JOIN public.podcasts p ON p."Id" = l.content_id
    WHERE l.user_id = v_uid AND l.content_type = 'podcast'
  ),
  listened AS (
    SELECT DISTINCT podcast_id FROM public.listening_history WHERE user_id = v_uid
  )
  SELECT (jsonb_populate_record(NULL::public.podcasts, to_jsonb(p) - 'OwnerName' - 'OwnerEmail')).*
  FROM public.podcasts p
  WHERE p."Status" = 'published' AND p."IsPublic" = true
    AND p."CreatorId" <> v_uid
    AND p."Id" NOT IN (SELECT podcast_id FROM listened)
    AND (
      NOT EXISTS (SELECT 1 FROM my_categories)
      OR p."Category" IN (SELECT cat FROM my_categories)
    )
  ORDER BY p."TotalPlays" DESC
  LIMIT least(100, greatest(0, coalesce(p_limit, 12)));
END;
$function$;

CREATE OR REPLACE FUNCTION public.search_admin_users(p_query text DEFAULT ''::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    LIMIT least(100, greatest(0, coalesce(p_limit, 50))) OFFSET least(1000000, greatest(0, coalesce(p_offset, 0)))
  ) t;

  RETURN jsonb_build_object('rows', v_rows, 'total', v_total);
END;
$function$;

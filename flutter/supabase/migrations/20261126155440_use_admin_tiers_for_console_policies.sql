-- The admin permission matrix is independent of the creator profile role.
-- Use the same admin tier as the console's data routes without changing
-- the existing owner policies or the moderator creator-application policies.
alter policy "Admins can manage all reports" on public.content_reports
  to authenticated
  using ((select public.has_admin_permission('admin')))
  with check ((select public.has_admin_permission('admin')));

alter policy "Admins can manage DMCA notices" on public.dmca_notices
  to authenticated
  using ((select public.has_admin_permission('admin')))
  with check ((select public.has_admin_permission('admin')));

alter policy "Admins can manage moderation queue" on public.moderation_queue
  to authenticated
  using ((select public.has_admin_permission('admin')))
  with check ((select public.has_admin_permission('admin')));

alter policy "Admins can view all acceptances" on public.user_legal_acceptances
  to authenticated
  using ((select public.has_admin_permission('admin')));

-- The moderation RPC still referenced a removed users.display_name column.
CREATE OR REPLACE FUNCTION public.get_moderation_queue(
  p_status text DEFAULT 'open',
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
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
    LIMIT p_limit OFFSET p_offset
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
    LIMIT p_limit OFFSET p_offset
  ) t;

  RETURN jsonb_build_object('comment_reports', v_comment_reports,
                            'user_reports', v_user_reports);
END;
$$;

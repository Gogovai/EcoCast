CREATE OR REPLACE FUNCTION public.get_engagement_intel(
  p_creator_id uuid,
  p_days integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_days integer := COALESCE(p_days, 30);
  v_episodes jsonb;
  v_summary jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '42501';
  END IF;

  IF p_creator_id IS NULL THEN
    RAISE EXCEPTION 'creator_required' USING ERRCODE = '22023';
  END IF;

  IF p_creator_id <> v_uid AND NOT public.is_admin(v_uid) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;

  IF v_days < 1 OR v_days > 365 THEN
    RAISE EXCEPTION 'invalid_days' USING ERRCODE = '22023';
  END IF;
  -- Per-episode engagement data
  SELECT jsonb_agg(ep_data) INTO v_episodes
  FROM (
    SELECT jsonb_build_object(
      'episode_id', e."Id",
      'episode_title', e."Title",
      'total_listeners', COUNT(DISTINCT ee.user_id),
      'avg_consumption_pct',
        CASE
          WHEN EXTRACT(EPOCH FROM e."Duration") > 0 THEN COALESCE((
            SELECT ROUND(AVG(
              CASE
                WHEN per_user.completed THEN 100::numeric
                ELSE LEAST(
                  100::numeric,
                  GREATEST(
                    0::numeric,
                    per_user.max_position / EXTRACT(EPOCH FROM e."Duration") * 100
                  )
                )
              END
            ), 1)
            FROM (
              SELECT ee2.user_id,
                     BOOL_OR(ee2.event_type = 'complete') AS completed,
                     MAX(ee2.position_seconds)::numeric AS max_position
              FROM public.engagement_events ee2
              WHERE ee2.episode_id = e."Id"
              GROUP BY ee2.user_id
            ) per_user
          ), 0)
          ELSE 0
        END,
      'completion_rate',
        ROUND(COUNT(DISTINCT CASE WHEN ee.event_type = 'complete' THEN ee.user_id END)::numeric / 
              NULLIF(COUNT(DISTINCT CASE WHEN ee.event_type = 'play' THEN ee.user_id END), 0) * 100, 1),
      'avg_listen_seconds', (
        SELECT COALESCE(AVG(ee2.position_seconds), 0)
        FROM public.engagement_events ee2
        WHERE ee2.episode_id = e."Id" AND ee2.event_type = 'pause'
      ),
      'skip_forward_count', COUNT(CASE WHEN ee.event_type = 'seek_forward' THEN 1 END),
      'skip_backward_count', COUNT(CASE WHEN ee.event_type = 'seek_backward' THEN 1 END),
      'pause_points', (
        SELECT jsonb_agg(t.minute_mark)
        FROM (
          SELECT DISTINCT (ee3.position_seconds::int / 60) AS minute_mark
          FROM public.engagement_events ee3
          WHERE ee3.episode_id = e."Id" AND ee3.event_type = 'pause'
          ORDER BY minute_mark
          LIMIT 10
        ) t
      )
    ) AS ep_data
    FROM public.episodes e
    JOIN public.podcasts p ON p."Id" = e."PodcastId"
    LEFT JOIN public.engagement_events ee ON ee.episode_id = e."Id"
    WHERE p."CreatorId" = p_creator_id
      AND e."CreatedAt" >= NOW() - (v_days || ' days')::interval
    GROUP BY e."Id", e."Title", e."Duration"
    ORDER BY e."CreatedAt" DESC
    LIMIT 20
  ) sub;

  -- Overall summary
  SELECT jsonb_build_object(
    'avg_completion_rate', (
      SELECT ROUND(COUNT(CASE WHEN event_type = 'complete' THEN 1 END)::numeric / 
                    NULLIF(COUNT(CASE WHEN event_type = 'play' THEN 1 END), 0) * 100, 1)
      FROM public.engagement_events ee
      JOIN public.episodes e ON e."Id" = ee.episode_id
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE p."CreatorId" = p_creator_id
        AND ee.created_at >= NOW() - (v_days || ' days')::interval
    ),
    'total_engagement_events', (
      SELECT COUNT(*)
      FROM public.engagement_events ee
      JOIN public.episodes e ON e."Id" = ee.episode_id
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE p."CreatorId" = p_creator_id
        AND ee.created_at >= NOW() - (v_days || ' days')::interval
    )
  ) INTO v_summary;

  RETURN jsonb_build_object(
    'episodes', COALESCE(v_episodes, '[]'::jsonb),
    'summary', COALESCE(v_summary, '{}'::jsonb)
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_engagement_intel(uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_engagement_intel(uuid, integer) TO authenticated, service_role;

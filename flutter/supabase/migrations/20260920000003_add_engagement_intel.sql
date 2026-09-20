-- Engagement Intel: listening behavior analytics
CREATE TABLE IF NOT EXISTS public.engagement_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  event_type text NOT NULL CHECK (event_type IN ('play', 'pause', 'seek_forward', 'seek_backward', 'skip', 'complete', 'speed_change')),
  position_seconds real NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- RPC for engagement analytics
CREATE OR REPLACE FUNCTION public.get_engagement_intel(
  p_creator_id uuid,
  p_days integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_episodes jsonb;
  v_summary jsonb;
BEGIN
  -- Per-episode engagement data
  SELECT jsonb_agg(ep_data) INTO v_episodes
  FROM (
    SELECT jsonb_build_object(
      'episode_id', e."Id",
      'episode_title', e."Title",
      'total_listeners', COUNT(DISTINCT ee.user_id),
      'avg_consumption_pct', 
        CASE WHEN e."Duration" > 0 
        THEN ROUND(COUNT(DISTINCT ee.user_id)::numeric / NULLIF(COUNT(DISTINCT CASE WHEN ee.event_type = 'play' THEN ee.user_id END), 0) * 100, 1)
        ELSE 0 END,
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
        SELECT jsonb_agg(DISTINCT (ee3.position_seconds::int / 60))
        FROM public.engagement_events ee3
        WHERE ee3.episode_id = e."Id" AND ee3.event_type = 'pause'
        LIMIT 10
      )
    ) AS ep_data
    FROM public.episodes e
    JOIN public.podcasts p ON p."Id" = e."PodcastId"
    LEFT JOIN public.engagement_events ee ON ee.episode_id = e."Id"
    WHERE p."CreatorId" = p_creator_id
      AND e."CreatedAt" >= NOW() - (p_days || ' days')::interval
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
        AND ee.created_at >= NOW() - (p_days || ' days')::interval
    ),
    'total_engagement_events', (
      SELECT COUNT(*)
      FROM public.engagement_events ee
      JOIN public.episodes e ON e."Id" = ee.episode_id
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE p."CreatorId" = p_creator_id
        AND ee.created_at >= NOW() - (p_days || ' days')::interval
    )
  ) INTO v_summary;

  RETURN jsonb_build_object(
    'episodes', COALESCE(v_episodes, '[]'::jsonb),
    'summary', COALESCE(v_summary, '{}'::jsonb)
  );
END;
$$;

ALTER TABLE public.engagement_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users insert own events" ON public.engagement_events;
CREATE POLICY "Users insert own events" ON public.engagement_events FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Creators view episode events" ON public.engagement_events;
CREATE POLICY "Creators view episode events" ON public.engagement_events FOR SELECT USING (
  episode_id IN (
    SELECT e."Id" FROM public.episodes e
    JOIN public.podcasts p ON p."Id" = e."PodcastId"
    WHERE p."CreatorId" = auth.uid()
  )
);

CREATE INDEX IF NOT EXISTS idx_engagement_events_episode_id ON public.engagement_events (episode_id);
CREATE INDEX IF NOT EXISTS idx_engagement_events_user_id ON public.engagement_events (user_id);
CREATE INDEX IF NOT EXISTS idx_engagement_events_created_at ON public.engagement_events (created_at);

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.engagement_events TO authenticated;
GRANT ALL ON public.engagement_events TO service_role;

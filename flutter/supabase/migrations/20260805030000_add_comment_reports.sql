-- EcoCast: comment / live-message reporting for moderation.
--
-- One row per (reporter, content) pair — a user can report a given
-- message once. `content_type` distinguishes episode comments from live
-- room messages; `content_id` holds the DB id (uuid for live messages,
-- integer id for episode comments). Reports are opened by listeners,
-- reviewed by moderators out-of-band (admin view), and flipped to
-- `resolved` / `dismissed`.

CREATE TABLE IF NOT EXISTS public.comment_reports (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  reporter_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  content_type text NOT NULL CHECK (content_type IN ('episode', 'live')),
  content_id text NOT NULL,
  author_id uuid REFERENCES public.users (id) ON DELETE SET NULL,
  reason text NOT NULL,
  status text NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'resolved', 'dismissed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (reporter_id, content_type, content_id)
);

CREATE INDEX IF NOT EXISTS comment_reports_status_idx
  ON public.comment_reports (status, created_at);

-- ── RLS: reporters own their reports; moderators read through the admin
-- review tooling (outside this migration).
ALTER TABLE public.comment_reports ENABLE ROW LEVEL SECURITY;

CREATE POLICY comment_reports_owner ON public.comment_reports
  FOR ALL
  USING (reporter_id = auth.uid())
  WITH CHECK (reporter_id = auth.uid());

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['comment_reports'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

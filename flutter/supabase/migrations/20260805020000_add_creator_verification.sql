-- EcoCast: creator verification workflow.
--
-- Two tables:
--   • creator_verification_submissions — one submission per creator with a
--     lifecycle status: pending → submitted → approved | rejected
--   • verification_documents           — one row per uploaded file (government
--     ID, proof of address, selfie), each with its own review status
--
-- Files live in the private `verification` storage bucket (folder
-- `{user_id}/`); the DB rows hold the object path + metadata. All rows are
-- owner-scoped via RLS — reviewers access documents through a moderator
-- review path outside this migration.

-- ── 1. Submissions ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.creator_verification_submissions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  "PublicId" bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
  user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'submitted', 'approved', 'rejected')),
  document_type text,
  selfie_url text,
  review_note text,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id)
);

-- ── 2. Documents ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.verification_documents (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  submission_id uuid REFERENCES public.creator_verification_submissions (id)
    ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  document_type text NOT NULL
    CHECK (document_type IN (
      'government_id', 'passport', 'drivers_license',
      'proof_of_address', 'selfie'
    )),
  file_path text NOT NULL,
  file_name text,
  mime_type text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  uploaded_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS verification_documents_submission_idx
  ON public.verification_documents (submission_id);

-- ── 3. Private storage bucket ───────────────────────────────────────────
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'verification',
  'verification',
  false,
  15728640, -- 15 MB per file
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO NOTHING;

-- ── 4. Row-Level Security ───────────────────────────────────────────────

ALTER TABLE public.creator_verification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.verification_documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY verification_submissions_owner ON public.creator_verification_submissions
  FOR ALL
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY verification_documents_owner ON public.verification_documents
  FOR ALL
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Storage: owners read/write only inside their own folder.
CREATE POLICY verification_storage_owner ON storage.objects
  FOR ALL
  USING (
    bucket_id = 'verification'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'verification'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- ── 5. Submit RPC ───────────────────────────────────────────────────────
-- Flips the caller's submission to `submitted` for human review.
CREATE OR REPLACE FUNCTION public.submit_verification()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_submission uuid;
BEGIN
  SELECT id INTO v_submission
  FROM public.creator_verification_submissions
  WHERE user_id = auth.uid();

  IF v_submission IS NULL THEN
    INSERT INTO public.creator_verification_submissions (user_id, status, submitted_at)
    VALUES (auth.uid(), 'submitted', now())
    RETURNING id INTO v_submission;
  ELSE
    UPDATE public.creator_verification_submissions
    SET status = 'submitted', submitted_at = now(), updated_at = now()
    WHERE id = v_submission;
  END IF;

  RETURN jsonb_build_object('ok', true, 'status', 'submitted');
END;
$$;

REVOKE ALL ON FUNCTION public.submit_verification() FROM public;
GRANT EXECUTE ON FUNCTION public.submit_verification() TO authenticated;

-- ── 6. Sequence + realtime ──────────────────────────────────────────────
GRANT USAGE, SELECT ON SEQUENCE public."creator_verification_submissions_PublicId_seq"
  TO authenticated;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['creator_verification_submissions'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['verification_documents'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

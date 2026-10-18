CREATE OR REPLACE FUNCTION public.enqueue_for_moderation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_content_type public.moderation_content_type;
  v_content_id uuid;
  v_creator_id uuid;
  v_is_public boolean := false;
  v_parent_public boolean := false;
BEGIN
  IF TG_TABLE_SCHEMA <> 'public' THEN
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'podcasts' THEN
    v_content_type := 'podcast'::public.moderation_content_type;
    v_content_id := NEW."Id";
    v_creator_id := NEW."CreatorId";
    v_is_public := COALESCE(NEW."IsPublic", false)
                   AND NEW."Status" = 'published';
  ELSIF TG_TABLE_NAME = 'episodes' THEN
    v_content_type := 'episode'::public.moderation_content_type;
    v_content_id := NEW."Id";

    SELECT p."CreatorId",
           COALESCE(p."IsPublic", false) AND p."Status" = 'published'
      INTO v_creator_id, v_parent_public
    FROM public.podcasts p
    WHERE p."Id" = NEW."PodcastId";

    v_is_public := COALESCE(NEW."IsPublished", false)
                   AND NEW."Status" = 'published'
                   AND COALESCE(v_parent_public, false);
  ELSE
    RETURN NEW;
  END IF;

  IF v_content_id IS NULL OR v_creator_id IS NULL THEN
    RAISE EXCEPTION 'moderation_content_owner_missing'
      USING ERRCODE = '23503';
  END IF;

  INSERT INTO public.moderation_queue (
    content_type,
    content_id,
    creator_id,
    submission_data,
    status,
    auto_screening_status
  ) VALUES (
    v_content_type,
    v_content_id,
    v_creator_id,
    to_jsonb(NEW),
    CASE
      WHEN v_is_public THEN 'pending'::public.moderation_status
      ELSE 'auto_approved'::public.moderation_status
    END,
    'pending'::public.auto_screening_status
  )
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enqueue_for_moderation() FROM PUBLIC, anon, authenticated;

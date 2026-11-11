-- Owner-authorized, transactional publication of an existing Live recording.
-- Storage promotion occurs separately, but episode and parent-show metadata
-- are committed together and are safe to retry after an interrupted response.
CREATE OR REPLACE FUNCTION public.save_live_recording_review(
  p_episode_id bigint,
  p_title text,
  p_description text,
  p_tags text[],
  p_podcast_id uuid DEFAULT NULL,
  p_audio_url text DEFAULT NULL,
  p_publish boolean DEFAULT false,
  p_publish_podcast boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  owner_id uuid := (SELECT auth.uid());
  episode_row public.episodes%ROWTYPE;
  podcast_row public.podcasts%ROWTYPE;
  effective_audio text;
  result_row public.episodes%ROWTYPE;
BEGIN
  IF owner_id IS NULL THEN
    RAISE EXCEPTION 'Sign in before editing a recording.' USING ERRCODE='42501';
  END IF;
  IF p_episode_id IS NULL OR p_episode_id <= 0
     OR nullif(btrim(p_title),'') IS NULL
     OR nullif(btrim(p_description),'') IS NULL
     OR char_length(p_title) > 200 OR char_length(p_description) > 5000
     OR array_length(p_tags,1) > 30 THEN
    RAISE EXCEPTION 'Invalid recording details.' USING ERRCODE='22023';
  END IF;

  SELECT * INTO episode_row
  FROM public.episodes
  WHERE "PublicId" = p_episode_id AND "CreatorId" = owner_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recording not found or not owned by you.' USING ERRCODE='42501';
  END IF;

  -- Unpublishing also requires moving its public audio back to private
  -- storage. Do not deceptively label publicly accessible audio a draft.
  IF NOT p_publish AND episode_row."IsPublished" THEN
    RAISE EXCEPTION 'Unpublishing a public recording requires a separate private-storage action.'
      USING ERRCODE='22023';
  END IF;

  IF p_publish_podcast AND (NOT p_publish OR p_podcast_id IS NULL) THEN
    RAISE EXCEPTION 'Podcast publication requires a selected show and public episode.'
      USING ERRCODE='22023';
  END IF;

  IF p_podcast_id IS NOT NULL THEN
    SELECT * INTO podcast_row
    FROM public.podcasts
    WHERE "Id" = p_podcast_id AND "CreatorId" = owner_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'The selected podcast is not yours.' USING ERRCODE='42501';
    END IF;
    IF p_publish AND NOT p_publish_podcast
       AND (NOT podcast_row."IsPublic" OR podcast_row."Status" <> 'published') THEN
      RAISE EXCEPTION 'Publish the selected podcast before publishing an episode.'
        USING ERRCODE='22023';
    END IF;
  END IF;

  effective_audio := COALESCE(nullif(btrim(p_audio_url),''), episode_row."AudioUrl");
  IF p_publish THEN
    IF nullif(btrim(effective_audio),'') IS NULL
       OR effective_audio LIKE 'recording-drafts/%' THEN
      RAISE EXCEPTION 'A public audio file must be secured before publication.'
        USING ERRCODE='22023';
    END IF;
    -- A private draft must only be promoted to a public object in the
    -- creator's own Storage path; reject arbitrary hostnames and URLs.
    IF episode_row."AudioUrl" LIKE 'recording-drafts/%'
       AND (p_audio_url IS NULL
         OR p_audio_url NOT LIKE
           ('https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/'
            || owner_id::text || '/%')) THEN
      RAISE EXCEPTION 'Public audio must be stored in the creator namespace.'
        USING ERRCODE='22023';
    END IF;
  END IF;

  IF p_publish_podcast THEN
    UPDATE public.podcasts
    SET "IsPublic"=true,
        "Status"='published',
        "PublishedAt"=COALESCE("PublishedAt",now()),
        "UpdatedAt"=now()
    WHERE "Id"=p_podcast_id AND "CreatorId"=owner_id;
  END IF;

  UPDATE public.episodes
  SET "Title"=btrim(p_title),
      "Description"=btrim(p_description),
      "Tags"=COALESCE(p_tags, ARRAY[]::text[]),
      "PodcastId"=p_podcast_id,
      "AudioUrl"=effective_audio,
      "Status"=CASE WHEN p_publish THEN 'published' ELSE 'draft' END,
      "IsPublished"=p_publish,
      "PublishedAt"=CASE WHEN p_publish
                         THEN COALESCE("PublishedAt",now())
                         ELSE NULL END,
      "UpdatedAt"=now()
  WHERE "PublicId"=p_episode_id AND "CreatorId"=owner_id
  RETURNING * INTO result_row;

  RETURN jsonb_build_object(
    'PublicId', result_row."PublicId",
    'Status', result_row."Status",
    'IsPublished', result_row."IsPublished",
    'AudioUrl', result_row."AudioUrl",
    'PodcastId', result_row."PodcastId"
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.save_live_recording_review(bigint,text,text,text[],uuid,text,boolean,boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_live_recording_review(bigint,text,text,text[],uuid,text,boolean,boolean)
  TO authenticated;

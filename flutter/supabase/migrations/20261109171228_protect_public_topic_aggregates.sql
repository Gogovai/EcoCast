-- Raw search counters may contain a single person's query. Public discovery
-- goes through the bounded, aggregated RPCs; clients never need the raw table.
REVOKE ALL ON TABLE public.search_trends FROM PUBLIC, anon, authenticated;

-- Topic names and counts must follow current show/episode visibility. Updating
-- visibility, publication or tags must remove obsolete public aggregates too.
CREATE OR REPLACE FUNCTION public.refresh_hashtag(p_tags text[])
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE
  t text;
  c bigint;
BEGIN
  FOR t IN SELECT DISTINCT tag FROM unnest(p_tags) tags(tag) WHERE tag IS NOT NULL AND tag<>'' ORDER BY tag
  LOOP
    -- Serializing the same tag prevents a concurrent visibility change from
    -- leaving a count calculated before another transaction committed.
    PERFORM pg_advisory_xact_lock(hashtextextended('ecocast:hashtag:' || t, 0));
    SELECT count(*) INTO c FROM (
      SELECT 1 FROM public.podcasts p
      WHERE p."Status"='published' AND p."IsPublic"=true AND t=ANY(p."Tags")
      UNION ALL
      SELECT 1 FROM public.episodes e JOIN public.podcasts p ON p."Id"=e."PodcastId"
      WHERE p."Status"='published' AND p."IsPublic"=true AND e."IsPublished"=true AND t=ANY(e."Tags")
    ) public_uses;
    IF c>0 THEN
      INSERT INTO public.hashtags(tag,usage_count,trending_score)
      VALUES(t,c,c::numeric)
      ON CONFLICT(tag) DO UPDATE SET usage_count=EXCLUDED.usage_count,
        trending_score=EXCLUDED.trending_score,last_trending_at=now();
    ELSE
      DELETE FROM public.hashtags WHERE tag=t;
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.touch_hashtags()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE
  affected_tags text[] := ARRAY[]::text[];
  podcast_id uuid;
BEGIN
  IF TG_OP<>'INSERT' THEN affected_tags:=affected_tags || coalesce(OLD."Tags",ARRAY[]::text[]); END IF;
  IF TG_OP<>'DELETE' THEN affected_tags:=affected_tags || coalesce(NEW."Tags",ARRAY[]::text[]); END IF;
  IF TG_TABLE_NAME='podcasts' THEN
    IF TG_OP='DELETE' THEN podcast_id:=OLD."Id"; ELSE podcast_id:=NEW."Id"; END IF;
    SELECT affected_tags || coalesce(array_agg(tag),ARRAY[]::text[]) INTO affected_tags
    FROM public.episodes e CROSS JOIN LATERAL unnest(e."Tags") tags(tag)
    WHERE e."PodcastId"=podcast_id;
  END IF;
  PERFORM public.refresh_hashtag(affected_tags);
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_hashtags()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
  -- Include currently stored names so stale private-only tags are removed.
  PERFORM public.refresh_hashtag(array_agg(tag ORDER BY tag)) FROM (
    SELECT h.tag FROM public.hashtags h
    UNION SELECT unnest(p."Tags") FROM public.podcasts p
    UNION SELECT unnest(e."Tags") FROM public.episodes e
  ) all_tags;
END;
$$;

DROP TRIGGER IF EXISTS refresh_hashtags_podcasts ON public.podcasts;
CREATE TRIGGER refresh_hashtags_podcasts
  AFTER INSERT OR DELETE OR UPDATE OF "Tags","Status","IsPublic" ON public.podcasts
  FOR EACH ROW EXECUTE FUNCTION public.touch_hashtags();
DROP TRIGGER IF EXISTS refresh_hashtags_episodes ON public.episodes;
CREATE TRIGGER refresh_hashtags_episodes
  AFTER INSERT OR DELETE OR UPDATE OF "Tags","IsPublished","PodcastId" ON public.episodes
  FOR EACH ROW EXECUTE FUNCTION public.touch_hashtags();

REVOKE ALL ON FUNCTION public.refresh_hashtag(text[]) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.refresh_hashtags() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.touch_hashtags() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_hashtag(text[]),public.refresh_hashtags() TO service_role;
REVOKE ALL ON TABLE public.hashtags FROM PUBLIC,anon,authenticated;
GRANT SELECT ON TABLE public.hashtags TO anon,authenticated;

-- Rebuild only this derived index, inside the migration transaction. No source
-- content, listening data or user searches are changed.
SELECT public.refresh_hashtags();

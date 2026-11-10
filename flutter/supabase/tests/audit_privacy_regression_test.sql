-- Run after all EcoCast audit migrations (e.g. supabase test db).
-- Read-only assertions: no fixtures, no user data is modified.
DO $verify$
DECLARE
  v_name text;
  v_definition text;
BEGIN
  IF has_table_privilege('anon','public.podcasts','TRUNCATE') OR
     has_table_privilege('authenticated','public.podcasts','TRUNCATE') THEN
    RAISE EXCEPTION 'RLS bypass: TRUNCATE remains client accessible';
  END IF;
  IF has_column_privilege('authenticated','public.profiles','contact_email','SELECT') OR
     has_column_privilege('authenticated','public.profiles','date_of_birth','SELECT') OR
     has_column_privilege('authenticated','public.profiles','age_verification_method','SELECT') THEN
    RAISE EXCEPTION 'Private profile columns remain broadly selectable';
  END IF;
  IF has_column_privilege('anon','public.podcasts','OwnerEmail','SELECT') OR
     has_column_privilege('authenticated','public.podcasts','OwnerEmail','SELECT') THEN
    RAISE EXCEPTION 'Private podcast publisher contact remains selectable';
  END IF;
  IF NOT has_column_privilege('anon','public.podcasts','Title','SELECT') OR
     NOT has_column_privilege('authenticated','public.profiles','display_name','SELECT') THEN
    RAISE EXCEPTION 'Public profile/podcast fields are no longer readable';
  END IF;
  IF has_function_privilege('anon','public.get_my_profile_sensitive()','EXECUTE') OR
     NOT has_function_privilege('authenticated','public.get_my_profile_sensitive()','EXECUTE') THEN
    RAISE EXCEPTION 'Owner-only sensitive profile RPC permissions incorrect';
  END IF;
  IF (SELECT public FROM storage.buckets WHERE id='recording-drafts') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Unpublished recording bucket is not private';
  END IF;
  FOREACH v_name IN ARRAY ARRAY[
    'discover_search','get_discover_shelves','get_filtered_podcasts',
    'get_trending','get_recommendations'
  ] LOOP
    SELECT pg_get_functiondef(p.oid) INTO v_definition
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname=v_name LIMIT 1;
    IF v_definition IS NULL OR position('"IsPublic" = true' IN v_definition)=0 THEN
      RAISE EXCEPTION 'Public visibility predicate missing from %', v_name;
    END IF;
  END LOOP;
  IF (public.get_discover_shelves()::text LIKE '%OwnerEmail%') THEN
    RAISE EXCEPTION 'Discover RPC still returns OwnerEmail';
  END IF;
  IF has_function_privilege(
       'anon',
       'public.save_live_recording_review(bigint,text,text,text[],uuid,text,boolean,boolean)',
       'EXECUTE'
     )
     OR NOT has_function_privilege(
       'authenticated',
       'public.save_live_recording_review(bigint,text,text,text[],uuid,text,boolean,boolean)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Live recording publication RPC grants are unsafe';
  END IF;
END
$verify$;

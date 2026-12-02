-- Scripture cache entries are shared across rooms. Only a trusted backend may populate them.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.bible_scripture_cache
  FROM PUBLIC, anon, authenticated;

ALTER POLICY "Hosts can insert scriptures" ON public.bible_scripture_cache
  TO service_role;
;

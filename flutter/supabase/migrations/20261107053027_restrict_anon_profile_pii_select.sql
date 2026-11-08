-- Applied to production as 20261107053027.
-- Anonymous clients can retrieve only public display fields, not profile PII.
-- Authenticated SELECT is deliberately retained pending compatible web deploy.
REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
ON public.profiles FROM anon;
GRANT SELECT (id, display_name, username, bio, avatar_url, cover_url,
              website, country, created_at, updated_at)
ON public.profiles TO anon;

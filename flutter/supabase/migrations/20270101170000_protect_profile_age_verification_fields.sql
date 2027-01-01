-- Age verification is a server-controlled trust signal. Authenticated users
-- may edit ordinary profile identity/contact fields, but cannot self-assert
-- date of birth or set age_verified/verification metadata through PostgREST.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.profiles FROM authenticated;
REVOKE INSERT, UPDATE (contact_email, date_of_birth, age_verified,
  age_verification_method, age_verified_at)
  ON TABLE public.profiles FROM authenticated;

GRANT INSERT (id, display_name, username, bio, avatar_url, cover_url,
  website, contact_email, country)
  ON TABLE public.profiles TO authenticated;
GRANT UPDATE (display_name, username, bio, avatar_url, cover_url,
  website, contact_email, country)
  ON TABLE public.profiles TO authenticated;

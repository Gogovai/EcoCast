-- Production migration recovered from recorded Supabase SQL; version 20261105205300.
REVOKE TRUNCATE, TRIGGER ON TABLE public.profiles FROM anon, authenticated;

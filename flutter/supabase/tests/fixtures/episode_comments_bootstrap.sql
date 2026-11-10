-- Disposable schema for the episode moderation API. No private users table is
-- created: author presentation must use the public profiles projection.
DO $$ BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
CREATE SCHEMA auth;
GRANT USAGE ON SCHEMA auth, public TO anon, authenticated;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid
$$;
CREATE TABLE public.podcasts("Id" uuid PRIMARY KEY, "CreatorId" uuid NOT NULL);
CREATE TABLE public.episodes("Id" uuid PRIMARY KEY, "PublicId" integer,
 "PodcastId" uuid REFERENCES public.podcasts("Id"), "CreatorId" uuid, "Title" text);
CREATE TABLE public.profiles(id uuid PRIMARY KEY, display_name text, avatar_url text);
CREATE TABLE public.comments(id bigint PRIMARY KEY, episode_id uuid REFERENCES public.episodes("Id"),
 user_id uuid, body text, likes_count integer DEFAULT 0, created_at timestamptz DEFAULT now());
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;
-- Direct access is deliberately unavailable; the RPC must enforce its own
-- ownership predicates even when its definer bypasses table policies.

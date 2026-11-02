-- Prevent self-follow at the database boundary. The client repository also
-- validates this case, but the database constraint protects every writer.
ALTER TABLE public.user_follows
  DROP CONSTRAINT IF EXISTS user_follows_no_self_follow;

ALTER TABLE public.user_follows
  ADD CONSTRAINT user_follows_no_self_follow
  CHECK (follower_id <> following_id);

COMMENT ON CONSTRAINT user_follows_no_self_follow ON public.user_follows IS
  'A user cannot follow themselves. Enforced at the database level.';

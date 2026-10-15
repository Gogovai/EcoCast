-- Prevent self-follow by adding a CHECK constraint on user_follows table
-- A user cannot follow themselves

ALTER TABLE public.user_follows
  DROP CONSTRAINT IF EXISTS user_follows_no_self_follow;

ALTER TABLE public.user_follows
  ADD CONSTRAINT user_follows_no_self_follow
  CHECK (follower_id <> following_id);

COMMENT ON CONSTRAINT user_follows_no_self_follow ON public.user_follows IS
  'A user cannot follow themselves. Enforced at the database level.';

-- Also add the constraint check to the follow_repository for explicit error handling
-- The unique constraint already handles duplicate follows, but self-follow should
-- return a clear error message
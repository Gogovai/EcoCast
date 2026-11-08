-- Two low-risk missing FK indexes flagged by Supabase Performance Advisor.
-- Both tables were confirmed empty before creation.
CREATE INDEX IF NOT EXISTS idx_podcast_reviews_user_id ON public.podcast_reviews(user_id);
CREATE INDEX IF NOT EXISTS idx_podcast_user_settings_podcast_id ON public.podcast_user_settings(podcast_id);
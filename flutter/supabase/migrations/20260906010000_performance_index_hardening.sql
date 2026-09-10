-- Cover foreign-key columns used by joins/deletes and remove two exact
-- duplicate indexes identified by the Supabase performance advisor.
create index if not exists idx_admin_banners_created_by on public.admin_banners (created_by);
create index if not exists idx_admin_permissions_granted_by on public.admin_permissions (granted_by);
create index if not exists idx_blocked_users_blocked_user_id on public.blocked_users (blocked_user_id);
create index if not exists idx_coin_purchases_user_id on public.coin_purchases (user_id);
create index if not exists idx_comment_likes_comment_id on public.comment_likes (comment_id);
create index if not exists idx_comment_reports_author_id on public.comment_reports (author_id);
create index if not exists idx_comments_user_id on public.comments (user_id);
create index if not exists idx_episode_downloads_episode_id on public.episode_downloads (episode_id);
create index if not exists idx_live_room_bans_user_id on public.live_room_bans (user_id);
create index if not exists idx_live_speaker_requests_user_id on public.live_speaker_requests (user_id);
create index if not exists idx_platform_announcements_created_by on public.platform_announcements (created_by);
create index if not exists idx_playlist_followers_user_id on public.playlist_followers (user_id);
create index if not exists idx_playlist_items_episode_id on public.playlist_items (episode_id);
create index if not exists idx_playlists_user_id on public.playlists (user_id);
create index if not exists idx_podcast_follows_podcast_id on public.podcast_follows (podcast_id);
create index if not exists idx_verification_documents_user_id on public.verification_documents (user_id);

drop index if exists public.idx_episodes_podcast_publishedat;
drop index if exists public.idx_rooms_status_listeners;

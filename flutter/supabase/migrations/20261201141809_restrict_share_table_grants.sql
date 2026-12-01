revoke all on public.live_room_shares, public.share_events from public, anon, authenticated;
grant select, insert on public.live_room_shares, public.share_events to authenticated;


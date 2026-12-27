-- Fixed signature allowlist. Keep the existing function OIDs (RLS policy
-- dependencies), authorization checks, argument defaults and return types.
-- Never include rpc_internal in PostgREST exposed schemas.
set local lock_timeout='3s';
create schema rpc_internal;
revoke all on schema rpc_internal from public, anon, authenticated;
grant usage on schema rpc_internal to anon, authenticated, service_role;
alter default privileges in schema rpc_internal revoke execute on functions from public;

-- Fresh installs inherit EXECUTE from PUBLIC and anon on the uuid
-- overload. Normalize the documented signed-in policy before the strict check.
revoke execute on function public.is_admin(uuid) from public, anon;
grant execute on function public.is_admin(uuid) to authenticated;

-- These are trigger implementations, not directly callable APIs.
revoke execute on function public.fn_notify_on_comment(), public.fn_notify_on_episode(),
  public.fn_notify_on_follow(), public.fn_notify_on_gift(), public.fn_notify_on_live(),
  public.fn_notify_on_topup(), public.fn_notify_on_withdrawal(), public.fn_notify_push(),
  public.touch_hashtags() from public, anon, authenticated;

do $isolate$
declare
  target record;
  f record;
  params text;
  invocation text;
  body text;
  roles text;
  original regprocedure;
  signature text;
begin
 for target in select * from (values
  ('add_search_history(text)', false),
  ('admin_create_announcement(text, text, text, text)', false),
  ('admin_delete_banner(uuid)', false),
  ('admin_list_announcements()', false),
  ('admin_list_banners()', false),
  ('admin_resolve_report(uuid, text, text, text)', false),
  ('admin_review_verification(uuid, boolean, text)', false),
  ('admin_review_withdrawal(uuid, boolean, text)', false),
  ('admin_save_banner(uuid, text, text, text, text, boolean, integer)', false),
  ('admin_set_role(uuid, text)', false),
  ('admin_set_tier(uuid, text)', false),
  ('admin_set_user_status(uuid, text, text)', false),
  ('admin_verification_queue(integer, integer)', false),
  ('approve_speaker_request(uuid, uuid)', false),
  ('archive_notification(bigint)', false),
  ('become_creator()', false),
  ('become_creator(uuid)', false),
  ('bulk_notification_action(bigint[], text)', false),
  ('cancel_fan_club_membership(uuid)', false),
  ('cancel_speaker_request(uuid)', false),
  ('change_username(text)', false),
  ('clear_account_data(text)', false),
  ('create_stage_invitation(uuid, uuid)', false),
  ('delete_account()', false),
  ('delete_episode_comment(bigint)', false),
  ('delete_listening_history_entry(bigint)', false),
  ('delete_notification(bigint)', false),
  ('disconnect_speaker(uuid, uuid)', false),
  ('discover_search(text, integer, integer, integer, integer, integer, integer, integer, integer)', true),
  ('duplicate_playlist(bigint)', false),
  ('end_live_room(uuid)', false),
  ('ensure_user_profile()', false),
  ('ensure_wallet()', false),
  ('export_account_data()', false),
  ('get_admin_dashboard_metrics()', false),
  ('get_admin_financials()', false),
  ('get_admin_tier()', false),
  ('get_audit_logs(integer, integer)', false),
  ('get_creator_comments(integer)', false),
  ('get_creator_dashboard(text)', false),
  ('get_discover_shelves()', true),
  ('get_engagement_intel(uuid, integer)', false),
  ('get_episode_stats(uuid)', true),
  ('get_filtered_podcasts(text, text, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text, integer, integer)', true),
  ('get_followers(uuid, integer, integer)', true),
  ('get_following(uuid, integer, integer)', true),
  ('get_live_rooms(text, text, uuid, integer, integer)', true),
  ('get_moderation_queue(text, integer, integer)', false),
  ('get_my_podcast_owner_details(bigint)', false),
  ('get_my_profile_sensitive()', false),
  ('get_personal_feed(integer, boolean)', false),
  ('get_popular_creators(integer)', true),
  ('get_profile_stats(uuid)', true),
  ('get_recommendations(integer)', false),
  ('get_search_suggestions(text, integer)', true),
  ('get_standalone_episodes(text, integer, integer)', true),
  ('get_trending(integer)', true),
  ('get_trending_searches(integer)', true),
  ('get_wallet_snapshot()', false),
  ('get_withdrawal_requests()', false),
  ('has_active_premium()', false),
  ('has_admin_permission(text)', false),
  ('heartbeat_live_room(uuid)', false),
  ('invite_speaker(uuid, uuid)', false),
  ('is_admin()', false),
  ('is_admin(uuid)', false),
  ('is_creator()', false),
  ('join_fan_club(uuid)', false),
  ('join_live_room(uuid)', false),
  ('leave_live_room(uuid)', false),
  ('leave_stage(uuid)', false),
  ('mark_all_notifications_read()', false),
  ('mark_notification_read(bigint)', false),
  ('mute_speaker(uuid, uuid, boolean)', false),
  ('record_play(uuid, integer, integer)', false),
  ('record_search(text)', false),
  ('register_push_token(text, text)', false),
  ('reject_speaker_request(uuid, uuid)', false),
  ('reorder_playlist_items(bigint, bigint[])', false),
  ('request_to_speak(uuid)', false),
  ('request_withdrawal(numeric, text, text)', false),
  ('respond_stage_invitation(uuid, boolean)', false),
  ('restore_notification(bigint)', false),
  ('save_live_recording_review(bigint, text, text, text[], uuid, text, boolean, boolean)', false),
  ('save_search(text, text)', false),
  ('save_settings(jsonb)', false),
  ('search_admin_users(text, integer, integer)', false),
  ('search_notifications(text, integer, integer)', false),
  ('search_profiles(text)', true),
  ('send_gift(uuid, uuid, integer)', false),
  ('send_live_message(uuid, text, text, uuid)', false),
  ('send_live_reaction(uuid, text)', false),
  ('send_super_chat(bigint, text, integer)', false),
  ('set_live_room_greeting(uuid, text)', false),
  ('set_member_role(uuid, uuid, text)', false),
  ('set_search_pinned(text, boolean)', false),
  ('start_live_room(text, text, text, text, text)', false),
  ('submit_creator_application()', false),
  ('submit_verification()', false),
  ('toggle_comment_like(bigint)', false),
  ('unregister_push_token(text)', false),
  ('update_badge()', false)
 ) as approved(identity_args, guest) loop
  signature := 'public.'||target.identity_args;
  original := to_regprocedure(signature);
  select p.*,pg_get_function_arguments(p.oid) args,pg_get_function_result(p.oid) result
    into strict f from pg_proc p where p.oid=original and p.prosecdef and p.prokind='f'
    and p.proowner='postgres'::regrole and p.provariadic=0
    and has_function_privilege('authenticated',p.oid,'execute')
    and has_function_privilege('anon',p.oid,'execute')=target.guest;
  select coalesce(string_agg('$'||i::text,', ' order by i),'') into params
    from generate_series(1,f.pronargs) i;
  roles := case when target.guest then 'anon, authenticated, service_role'
    else 'authenticated, service_role' end;
  -- These helpers are only used by trusted routines, never by the client.
  if target.identity_args in ('add_search_history(text)','update_badge()','get_withdrawal_requests()','ensure_wallet()','get_my_podcast_owner_details(bigint)') then
    execute format('revoke execute on function %s from public,anon,authenticated',signature);
    continue;
  end if;
  execute format('alter function %s set schema rpc_internal',signature);
  execute format('revoke all on function rpc_internal.%s from public,anon,authenticated,service_role',target.identity_args);
  execute format('grant execute on function rpc_internal.%s to %s',target.identity_args,roles);
  invocation := format('rpc_internal.%I(%s)',f.proname,params);
  body := case when target.guest then 'begin '
    else $guard$begin
    if current_user='authenticated' and auth.uid() is null then
      raise insufficient_privilege using message='Sign in required';
    end if;
    $guard$ end ||
    case when f.proretset then 'return query select * from '||invocation
      when f.prorettype='void'::regtype then 'perform '||invocation
      else 'return '||invocation end || '; end';
  execute format('create function public.%I(%s) returns %s language plpgsql security invoker %s set search_path=pg_catalog,pg_temp as %L',
    f.proname,f.args,f.result,case f.provolatile when 's' then 'stable' when 'i' then 'immutable' else 'volatile' end,body);
  execute format('revoke all on function %s from public, anon, authenticated, service_role', signature);
  execute format('grant execute on function %s to %s',signature,roles);
  if pg_get_function_arguments(to_regprocedure(signature)) is distinct from f.args or
    pg_get_function_result(to_regprocedure(signature)) is distinct from f.result then
    raise exception 'API signature changed for %',signature;
  end if;
 end loop;
end $isolate$;
notify pgrst,'reload schema';
do $verify$
begin
 if exists(select from pg_proc where pronamespace='public'::regnamespace and prosecdef and
 (has_function_privilege('anon',oid,'execute') or has_function_privilege('authenticated',oid,'execute')))
 then raise exception 'Direct privileged API grant'; end if;
 if exists(select from pg_proc p where p.pronamespace='rpc_internal'::regnamespace and (
 has_function_privilege('anon',p.oid,'execute') is distinct from has_function_privilege('anon',to_regprocedure('public.'||p.proname||'('||oidvectortypes(p.proargtypes)||')'),'execute')
 or not has_function_privilege('authenticated',p.oid,'execute')))
 then raise exception 'RPC privilege mismatch';end if;
 if has_schema_privilege('authenticated','rpc_internal','CREATE') or has_schema_privilege('anon','rpc_internal','CREATE') then raise exception 'Writable private schema';end if;
end $verify$;

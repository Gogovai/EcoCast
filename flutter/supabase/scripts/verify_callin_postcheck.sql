-- Post-apply invariants for the Podbean call-in migration, single result set.
-- Run: supabase db query --linked -f supabase/scripts/verify_callin_postcheck.sql
SELECT jsonb_pretty(jsonb_build_object(
  'rpcs_security_definer', (
    SELECT jsonb_object_agg(p.proname, jsonb_build_object(
             'security_definer', p.prosecdef,
             'owner', pg_get_userbyid(p.proowner)))
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname IN (
      'request_to_speak','cancel_speaker_request','approve_speaker_request',
      'reject_speaker_request','invite_speaker','mute_speaker','disconnect_speaker',
      'leave_stage','set_member_role','start_live_room','end_live_room',
      'send_live_message','p_claim_slot','p_release_slot','p_count_speakers','p_display_name')
  ),
  'legacy_send_live_message_overloads_expect_0', (
    SELECT count(*)
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'send_live_message'
      AND pg_get_function_identity_arguments(p.oid) = 'p_room_id uuid, p_message text, p_message_type text'
  ),
  'rpcs_granted_to_authenticated_expect_9', (
    SELECT count(*)
    FROM pg_proc f
    JOIN pg_namespace n ON n.oid = f.pronamespace
    WHERE n.nspname = 'public'
      AND f.proname IN ('request_to_speak','cancel_speaker_request','approve_speaker_request',
                        'reject_speaker_request','invite_speaker','mute_speaker','disconnect_speaker',
                        'leave_stage','set_member_role')
      AND has_function_privilege('authenticated', f.oid, 'EXECUTE')
  ),
  'end_stale_rooms_non_service_grants_expect_empty', (
    SELECT COALESCE(jsonb_agg(DISTINCT g.grantee), '[]'::jsonb)
    FROM pg_proc f
    JOIN pg_namespace n ON n.oid = f.pronamespace
    JOIN information_schema.routine_privileges g
      ON g.specific_name = f.proname AND g.routine_schema = 'public'
    WHERE n.nspname = 'public' AND f.proname = 'end_stale_rooms'
      AND g.grantee IN ('authenticated','anon','PUBLIC')
  ),
  'realtime_publication_tables_expect_4', (
    SELECT jsonb_agg(tablename ORDER BY tablename)
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
      AND tablename IN ('live_speaker_requests','live_room_members','live_callin_slots','live_room_messages')
  ),
  'live_callin_slots', (
    SELECT jsonb_build_object(
      'rls_enabled', c.relrowsecurity,
      'pk_columns', (
        SELECT jsonb_agg(kcu.column_name ORDER BY kcu.ordinal_position)
        FROM information_schema.table_constraints tc
        JOIN information_schema.key_column_usage kcu
          ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema
        WHERE tc.table_schema = 'public' AND tc.table_name = 'live_callin_slots'
          AND tc.constraint_type = 'PRIMARY KEY'
      )
    )
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'live_callin_slots'
  )
));

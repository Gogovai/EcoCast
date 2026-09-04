-- ============================================================================
-- EcoCast · realtime replica identity
-- ----------------------------------------------------------------------------
-- Postgres realtime only streams the columns in a table's replica identity.
-- The default identity ('d') sends only the primary key, so DELETE events on
-- live_room_members / live_speaker_requests arrived without RoomId / room_id
-- and user_id. That broke the Flutter app's live-room state streams: the
-- room-filtered subscription never matched a cancelled stage request, so a
-- listener who withdrew a raise-hand request stayed stuck in "pending" UI.
--
-- REPLICA IDENTITY FULL makes every delete/update payload carry all columns,
-- which the app's realtime filters (eq RoomId / eq room_id, user_id checks)
-- depend on. Idempotent — re-running is a no-op.
-- ============================================================================

ALTER TABLE public.live_room_members
  REPLICA IDENTITY FULL;

ALTER TABLE public.live_speaker_requests
  REPLICA IDENTITY FULL;

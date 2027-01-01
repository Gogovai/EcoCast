-- Preserve bounded, append-only live audio health history for post-session diagnosis.
-- The existing live_health_sample table is a latest-state cache keyed by
-- (room, member), and clear_room_health deletes it when a room ends. Keep that
-- live dashboard behavior while archiving each accepted sample separately.
CREATE TABLE IF NOT EXISTS private.live_health_sample_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  room uuid NOT NULL,
  member uuid NOT NULL,
  sampled timestamptz NOT NULL,
  state text NOT NULL,
  poor boolean NOT NULL,
  mic text NOT NULL,
  retries integer NOT NULL
);

ALTER TABLE private.live_health_sample_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.live_health_sample_history FROM PUBLIC, anon, authenticated;

CREATE INDEX IF NOT EXISTS live_health_history_room_sampled
  ON private.live_health_sample_history (room, sampled DESC);
CREATE INDEX IF NOT EXISTS live_health_history_member_sampled
  ON private.live_health_sample_history (member, sampled DESC);

CREATE OR REPLACE FUNCTION private.archive_live_health_sample()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' OR NEW.sampled IS DISTINCT FROM OLD.sampled THEN
    INSERT INTO private.live_health_sample_history
      (room, member, sampled, state, poor, mic, retries)
    VALUES
      (NEW.room, NEW.member, NEW.sampled, NEW.state, NEW.poor, NEW.mic, NEW.retries);

    -- Opportunistic bounded retention. History is kept for 30 days; cleanup
    -- is sampled so normal reporting is not forced to run a delete each time.
    IF random() < 0.001 THEN
      DELETE FROM private.live_health_sample_history
      WHERE sampled < now() - interval '30 days';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.archive_live_health_sample() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS archive_live_health_sample_history ON private.live_health_sample;
CREATE TRIGGER archive_live_health_sample_history
AFTER INSERT OR UPDATE ON private.live_health_sample
FOR EACH ROW EXECUTE FUNCTION private.archive_live_health_sample();

COMMENT ON TABLE private.live_health_sample_history IS
  'Append-only 30-day room/member health snapshots for post-broadcast diagnosis. Private; no client role access.';

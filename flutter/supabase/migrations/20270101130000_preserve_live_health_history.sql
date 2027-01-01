-- Preserve bounded, append-only live audio health history for post-session diagnosis.
-- The existing live_health_sample table is a latest-state cache keyed by
-- (room, member), and clear_room_health deletes it when a room ends. Keep that
-- live dashboard behavior while archiving important changes separately.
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
DECLARE
  v_last_sampled timestamptz;
  v_should_archive boolean := false;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_should_archive := true;
  ELSIF NEW.sampled IS DISTINCT FROM OLD.sampled THEN
    SELECT max(h.sampled)
    INTO v_last_sampled
    FROM private.live_health_sample_history h
    WHERE h.room = NEW.room AND h.member = NEW.member;

    -- Keep a 5-minute healthy-state heartbeat, plus every meaningful state,
    -- network, microphone or retry transition. This avoids storing every
    -- 45-second UI poll for every participant in a large room.
    v_should_archive :=
      NEW.state IS DISTINCT FROM OLD.state
      OR NEW.poor IS DISTINCT FROM OLD.poor
      OR NEW.mic IS DISTINCT FROM OLD.mic
      OR NEW.retries IS DISTINCT FROM OLD.retries
      OR v_last_sampled IS NULL
      OR v_last_sampled < NEW.sampled - interval '5 minutes';
  END IF;

  IF v_should_archive THEN
    INSERT INTO private.live_health_sample_history
      (room, member, sampled, state, poor, mic, retries)
    VALUES
      (NEW.room, NEW.member, NEW.sampled, NEW.state, NEW.poor, NEW.mic, NEW.retries);
  END IF;

  -- Approximate 30-day retention without running a delete on every sample.
  IF random() < 0.00001 THEN
    DELETE FROM private.live_health_sample_history
    WHERE sampled < now() - interval '30 days';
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
  'Private 30-day live health history: 5-minute healthy snapshots plus all state/network/mic/retry transitions.';


-- The client already reports live health every 45 seconds. Use that existing
-- authenticated signal as a participant-presence heartbeat, avoiding a
-- second timer/network request in Flutter. Error/idle transports are marked
-- offline; connected, connecting and audio-unlock-blocked users remain online.
CREATE OR REPLACE FUNCTION private.report_room_health(
  p_id bigint,
  p_state text,
  p_poor boolean,
  p_mic text,
  p_retries integer
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  r uuid;
  u uuid := auth.uid();
  v_host uuid;
  v_role text;
  v_presence_status text;
BEGIN
  IF u IS NULL OR p_state IS NULL OR p_mic IS NULL OR p_retries IS NULL
    OR p_state NOT IN ('connected','connecting','error','blocked','idle')
    OR p_mic NOT IN ('off','publishing','failed')
    OR p_retries NOT BETWEEN 0 AND 9999
  THEN
    RAISE EXCEPTION 'Invalid sample';
  END IF;

  SELECT x."Id", x."HostCreatorId"
  INTO r, v_host
  FROM public.live_audio_rooms x
  WHERE x."PublicId" = p_id
    AND x."Status" = 'live'
    AND (
      x."HostCreatorId" = u
      OR EXISTS (
        SELECT 1
        FROM public.live_room_members m
        WHERE m."RoomId" = x."Id"
          AND m."UserId" = u
          AND m."LeftAt" IS NULL
      )
    );

  IF r IS NULL THEN
    RETURN;
  END IF;

  IF v_host = u THEN
    v_role := 'host';
  ELSE
    SELECT m."Role"
    INTO v_role
    FROM public.live_room_members m
    WHERE m."RoomId" = r
      AND m."UserId" = u
      AND m."LeftAt" IS NULL
    ORDER BY m."JoinedAt" DESC
    LIMIT 1;

    IF v_role IS NULL THEN
      RETURN;
    END IF;
  END IF;

  v_presence_status := CASE
    WHEN p_state IN ('connected','connecting','blocked') THEN 'online'
    ELSE 'offline'
  END;

  INSERT INTO public.live_room_presence
    ("RoomId","UserId","Status","Role","JoinedAt","LastSeen")
  VALUES (r,u,v_presence_status,v_role,now(),now())
  ON CONFLICT ("RoomId","UserId") DO UPDATE SET
    "Status" = EXCLUDED."Status",
    "Role" = EXCLUDED."Role",
    "LastSeen" = now();

  INSERT INTO private.live_health_sample AS h
    (room,member,state,poor,mic,retries)
  VALUES (r,u,p_state,coalesce(p_poor,false),p_mic,p_retries)
  ON CONFLICT(room,member) DO UPDATE SET
    sampled=now(),
    state=excluded.state,
    poor=excluded.poor,
    mic=excluded.mic,
    retries=excluded.retries
  WHERE h.sampled < now()-interval '10 seconds';

  IF FOUND AND random() < 0.02 THEN
    DELETE FROM private.live_health_sample
    WHERE sampled < now()-interval '1 day';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION private.report_room_health(bigint,text,boolean,text,integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.report_room_health(bigint,text,boolean,text,integer)
  TO authenticated;

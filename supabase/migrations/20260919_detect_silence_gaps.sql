-- detect_silence_gaps: scans an episode's WaveformData (jsonb array of
-- normalised 0..1 amplitude samples) and returns contiguous silence regions
-- as a JSON array of {start, end} objects (in seconds).
--
-- Silence threshold: amplitude < 0.01 (approx -40 dB).
-- Minimum gap duration: 0.5 seconds.
-- Adjacent gaps closer than 0.25s are merged.

create or replace function detect_silence_gaps(p_episode_id uuid)
returns jsonb
language plpgsql
stable
as $$
declare
  v_waveform jsonb;
  v_duration_seconds numeric;
  v_sample_count int;
  v_sample_duration numeric;
  v_threshold constant numeric := 0.01;
  v_min_gap constant numeric := 0.5;
  v_merge_window constant numeric := 0.25;
  v_gaps jsonb := '[]'::jsonb;
  v_gap_start numeric := null;
  v_start_sec numeric;
  v_end_sec numeric;
  v_dur numeric;
  v_last_end numeric := null;
  i int;
  v_amp numeric;
begin
  -- Fetch waveform and duration.
  select "WaveformData",
         extract(epoch from "Duration")
  into v_waveform, v_duration_seconds
  from episodes
  where "Id" = p_episode_id;

  if v_waveform is null or v_duration_seconds is null or v_duration_seconds <= 0 then
    return '[]'::jsonb;
  end if;

  v_sample_count := jsonb_array_length(v_waveform);
  if v_sample_count = 0 then
    return '[]'::jsonb;
  end if;

  v_sample_duration := v_duration_seconds / v_sample_count;

  -- Scan for silence runs.
  for i in 0 .. v_sample_count - 1 loop
    v_amp := abs(((v_waveform ->> i)::numeric));

    if v_amp < v_threshold then
      -- Start or extend a silence run.
      if v_gap_start is null then
        v_gap_start := i;
      end if;
    else
      -- End of silence run.
      if v_gap_start is not null then
        v_start_sec := v_gap_start * v_sample_duration;
        v_end_sec := i * v_sample_duration;
        v_dur := v_end_sec - v_start_sec;

        if v_dur >= v_min_gap then
          -- Merge with previous gap if close enough.
          if v_last_end is not null
             and (v_start_sec - v_last_end) <= v_merge_window then
            -- Extend the last gap's end.
            v_gaps := jsonb_set(
              v_gaps,
              array[jsonb_array_length(v_gaps) - 1, 'end'],
              to_jsonb(v_end_sec)
            );
          else
            v_gaps := v_gaps || jsonb_build_array(
              jsonb_build_object('start', v_start_sec, 'end', v_end_sec)
            );
          end if;
          v_last_end := v_end_sec;
        end if;

        v_gap_start := null;
      end if;
    end if;
  end loop;

  -- Handle trailing silence.
  if v_gap_start is not null then
    v_start_sec := v_gap_start * v_sample_duration;
    v_end_sec := v_duration_seconds;
    v_dur := v_end_sec - v_start_sec;

    if v_dur >= v_min_gap then
      if v_last_end is not null
         and (v_start_sec - v_last_end) <= v_merge_window then
        v_gaps := jsonb_set(
          v_gaps,
          array[jsonb_array_length(v_gaps) - 1, 'end'],
          to_jsonb(v_end_sec)
        );
      else
        v_gaps := v_gaps || jsonb_build_array(
          jsonb_build_object('start', v_start_sec, 'end', v_end_sec)
        );
      end if;
    end if;
  end if;

  return v_gaps;
end;
$$;

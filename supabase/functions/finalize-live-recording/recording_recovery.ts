import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

type RecordingEpisode = { PublicId: number; AudioUrl: string | null };

/// Use both GUID generations during rollout. The legacy finalizer stored a
/// public URL as Guid; private drafts use an internal locator. Either can be
/// the winner of an earlier insert whose room-metadata response was lost.
export function recordingGuidCandidates(path: string, legacyPublicUrl: string) {
  return [`recording-drafts/${path}`, legacyPublicUrl];
}

export async function findOwnedRecording(
  client: SupabaseClient,
  ownerId: string,
  criteria: { episodePublicId?: number; guidCandidates?: string[] },
): Promise<RecordingEpisode | null> {
  if (
    !ownerId || (criteria.episodePublicId === undefined &&
      !criteria.guidCandidates?.length)
  ) {
    throw new Error("Recording recovery requires an owner and recording key.");
  }
  let query = client.from("episodes")
    .select('"PublicId", "AudioUrl"')
    .eq("CreatorId", ownerId);
  if (criteria.episodePublicId !== undefined) {
    if (
      !Number.isSafeInteger(criteria.episodePublicId) ||
      criteria.episodePublicId <= 0
    ) {
      throw new Error("Invalid recording recovery episode ID.");
    }
    query = query.eq("PublicId", criteria.episodePublicId);
  }
  if (criteria.guidCandidates?.length) {
    query = query.in("Guid", criteria.guidCandidates);
  }
  const { data, error } = await query.maybeSingle();
  if (error) {
    // A failed lookup is not evidence that no episode exists. Continuing
    // could move its audio and create a second episode with a different Guid.
    throw new Error(
      "Existing recording could not be verified. Retry finalization.",
    );
  }
  return data;
}

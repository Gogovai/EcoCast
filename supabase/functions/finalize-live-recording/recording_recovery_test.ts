import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  findOwnedRecording,
  recordingGuidCandidates,
} from "./recording_recovery.ts";

const owner = "creator-a";
const path = `${owner}/recording.mp3`;
const publicUrl =
  `https://example.supabase.co/storage/v1/object/public/audio/${path}`;
type Episode = {
  PublicId: number;
  AudioUrl: string | null;
  CreatorId: string;
  Guid: string;
};

Deno.test("retry recovers legacy public GUID instead of creating a new draft", async () => {
  const original = {
    PublicId: 42,
    AudioUrl: publicUrl,
    CreatorId: owner,
    Guid: publicUrl,
  };
  const episode = await findOwnedRecording(fakeClient([original]), owner, {
    guidCandidates: recordingGuidCandidates(path, publicUrl),
  });
  assert(episode?.PublicId === 42, "must recover the original episode");
  assert(
    episode.AudioUrl === publicUrl,
    "must retain original published audio",
  );
});

Deno.test("retry still recovers private GUID after publication changes AudioUrl", async () => {
  const episode = await findOwnedRecording(
    fakeClient([{
      PublicId: 43,
      AudioUrl: `${publicUrl}-published`,
      CreatorId: owner,
      Guid: `recording-drafts/${path}`,
    }]),
    owner,
    { guidCandidates: recordingGuidCandidates(path, publicUrl) },
  );
  assert(
    episode?.PublicId === 43,
    "private GUID remains the stable recording key",
  );
});

Deno.test("GUID and room-metadata recovery cannot return another creator's episode", async () => {
  const client = fakeClient([{
    PublicId: 44,
    AudioUrl: publicUrl,
    CreatorId: "creator-b",
    Guid: publicUrl,
  }]);
  assert(
    await findOwnedRecording(client, owner, {
      guidCandidates: recordingGuidCandidates(path, publicUrl),
    }) === null,
    "GUID lookup must be owner-scoped",
  );
  assert(
    await findOwnedRecording(client, owner, {
      episodePublicId: 44,
    }) === null,
    "metadata ID lookup must be owner-scoped",
  );
});

Deno.test("lookup errors stop finalization instead of implying a missing episode", async () => {
  let failed = false;
  try {
    await findOwnedRecording(
      fakeClient([], new Error("database unavailable")),
      owner,
      {
        guidCandidates: recordingGuidCandidates(path, publicUrl),
      },
    );
  } catch {
    failed = true;
  }
  assert(failed, "uncertain recovery must stop before any storage changes");
});

Deno.test("two historical matches require reconciliation instead of a new insert", async () => {
  let failed = false;
  try {
    await findOwnedRecording(
      fakeClient([
        { PublicId: 1, AudioUrl: publicUrl, CreatorId: owner, Guid: publicUrl },
        {
          PublicId: 2,
          AudioUrl: publicUrl,
          CreatorId: owner,
          Guid: `recording-drafts/${path}`,
        },
      ]),
      owner,
      { guidCandidates: recordingGuidCandidates(path, publicUrl) },
    );
  } catch {
    failed = true;
  }
  assert(failed, "ambiguous prior episodes must not create another duplicate");
});

function fakeClient(episodes: Episode[], failure: unknown = null): SupabaseClient {
  return {
    from(_table: "episodes") {
      return {
        select(_columns: string) {
          let rows = [...episodes];
          const query = {
            eq(column: string, value: unknown) {
              rows = rows.filter((row) =>
                row[column as keyof Episode] === value
              );
              return query;
            },
            in(column: string, values: readonly string[]) {
              rows = rows.filter((row) =>
                values.includes(String(row[column as keyof Episode]))
              );
              return query;
            },
            maybeSingle() {
              return Promise.resolve({
                data: rows.length === 1 ? rows[0] : null,
                error: failure ??
                  (rows.length > 1 ? new Error("multiple rows") : null),
              });
            },
          };
          return query;
        },
      };
    },
  } as unknown as SupabaseClient;
}

function assert(value: unknown, message: string): asserts value {
  if (!value) throw new Error(message);
}

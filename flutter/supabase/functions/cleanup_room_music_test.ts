import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  stopBackgroundAudioWorker,
  type AudioDispatchService,
  type AudioRoomService,
} from "./cleanup-room-music/stop_worker.ts";

Deno.test("stops the publisher and deletes a pending cold-start dispatch", async () => {
  const removed: string[] = [];
  const deleted: string[] = [];
  let participantPresent = true;
  let dispatchPresent = true;

  const rooms: AudioRoomService = {
    async listParticipants() {
      return participantPresent
        ? [{ identity: "audio-worker", metadata: '{"ecocast_role":"background_audio_publisher"}' }]
        : [];
    },
    async removeParticipant(_room, identity) {
      removed.push(identity);
      participantPresent = false;
    },
  };
  const dispatches: AudioDispatchService = {
    async listDispatch() {
      return dispatchPresent
        ? [{ id: "pending-job", agentName: "ecocast-background-audio" }]
        : [];
    },
    async deleteDispatch(id) {
      deleted.push(id);
      dispatchPresent = false;
    },
  };

  await stopBackgroundAudioWorker("room-1", rooms, dispatches, {
    sleep: async () => {},
  });

  assertEquals(removed, ["audio-worker"]);
  assertEquals(deleted, ["pending-job"]);
});

Deno.test("does not remove unrelated room participants or agent dispatches", async () => {
  const removed: string[] = [];
  const deleted: string[] = [];
  const rooms: AudioRoomService = {
    async listParticipants() {
      return [{ identity: "listener", metadata: '{"ecocast_role":"listener"}' }];
    },
    async removeParticipant(_room, identity) {
      removed.push(identity);
    },
  };
  const dispatches: AudioDispatchService = {
    async listDispatch() {
      return [{ id: "other-job", agentName: "unrelated-agent" }];
    },
    async deleteDispatch(id) {
      deleted.push(id);
    },
  };

  await stopBackgroundAudioWorker("room-2", rooms, dispatches, {
    sleep: async () => {},
  });

  assertEquals(removed, []);
  assertEquals(deleted, []);
});

Deno.test("treats an already-empty room as successfully cleaned", async () => {
  const rooms: AudioRoomService = {
    async listParticipants() { return []; },
    async removeParticipant() { throw new Error("should not be called"); },
  };
  const dispatches: AudioDispatchService = {
    async listDispatch() { return []; },
    async deleteDispatch() { throw new Error("should not be called"); },
  };

  await stopBackgroundAudioWorker("room-3", rooms, dispatches, {
    sleep: async () => {},
  });
});

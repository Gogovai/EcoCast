export interface AudioPublisherParticipant {
  identity: string;
  metadata?: string;
}

export interface AudioAgentDispatch {
  id: string;
  agentName: string;
}

export interface AudioRoomService {
  listParticipants(roomName: string): Promise<AudioPublisherParticipant[]>;
  removeParticipant(roomName: string, identity: string): Promise<unknown>;
}

export interface AudioDispatchService {
  listDispatch(roomName: string): Promise<AudioAgentDispatch[]>;
  deleteDispatch(id: string, roomName: string): Promise<unknown>;
}

const AGENT_NAME = "ecocast-background-audio";
const ROLE = "background_audio_publisher";

function isPublisher(participant: AudioPublisherParticipant): boolean {
  try {
    return JSON.parse(participant.metadata || "{}").ecocast_role === ROLE;
  } catch {
    return false;
  }
}

function isNotFound(error: unknown): boolean {
  return /(^|\D)404(\D|$)|not found|does not exist/i.test(String(error));
}

async function listParticipantsOrEmpty(
  rooms: AudioRoomService,
  roomName: string,
): Promise<AudioPublisherParticipant[]> {
  try {
    return await rooms.listParticipants(roomName);
  } catch (error) {
    if (isNotFound(error)) return [];
    throw error;
  }
}

async function listDispatchesOrEmpty(
  dispatches: AudioDispatchService,
  roomName: string,
): Promise<AudioAgentDispatch[]> {
  try {
    return await dispatches.listDispatch(roomName);
  } catch (error) {
    if (isNotFound(error)) return [];
    throw error;
  }
}

/**
 * Cancels a cold-start dispatch and disconnects any already joined publisher.
 * A bounded recheck handles the race where a dispatch becomes a participant
 * while the room-end cleanup request is in flight.
 */
export async function stopBackgroundAudioWorker(
  roomName: string,
  rooms: AudioRoomService,
  dispatches: AudioDispatchService,
  options: {
    attempts?: number;
    delayMs?: number;
    sleep?: (ms: number) => Promise<void>;
  } = {},
): Promise<void> {
  const attempts = Math.max(1, options.attempts ?? 10);
  const delayMs = Math.max(0, options.delayMs ?? 500);
  const sleep = options.sleep ?? ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)));

  let consecutiveEmptySnapshots = 0;
  for (let attempt = 0; attempt < attempts; attempt++) {
    const pending = await listDispatchesOrEmpty(dispatches, roomName);
    for (const job of pending.filter((item) => item.agentName === AGENT_NAME)) {
      try {
        await dispatches.deleteDispatch(job.id, roomName);
      } catch {
        // The worker may have claimed the dispatch between list and delete.
        // The participant check below determines whether it still needs removal.
      }
    }

    const participants = await listParticipantsOrEmpty(rooms, roomName);
    for (const participant of participants.filter(isPublisher)) {
      try {
        await rooms.removeParticipant(roomName, participant.identity);
      } catch {
        // A concurrent disconnect is harmless; verify the room again below.
      }
    }

    const [remainingParticipants, remainingDispatches] = await Promise.all([
      listParticipantsOrEmpty(rooms, roomName),
      listDispatchesOrEmpty(dispatches, roomName),
    ]);
    const publisherRemains = remainingParticipants.some(isPublisher);
    const dispatchRemains = remainingDispatches.some((item) => item.agentName === AGENT_NAME);
    if (!publisherRemains && !dispatchRemains) {
      // Require repeated empty observations to cover a dispatch being claimed
      // immediately before the cleanup request reached LiveKit.
      consecutiveEmptySnapshots++;
      if (consecutiveEmptySnapshots >= 3) return;
    } else {
      consecutiveEmptySnapshots = 0;
    }

    if (attempt < attempts - 1) await sleep(delayMs);
  }

  throw new Error("Background audio publisher did not stop before cleanup timed out.");
}

/** Maximum time a still-starting LiveKit job is safe to reuse. */
export const PENDING_DISPATCH_MAX_AGE_MS = 90_000;

/**
 * Preserve an identical, still-starting background-music dispatch on retry.
 * Match the initial command ID (the worker acknowledges that ID), but do not
 * indefinitely reuse a stuck/abandoned job with no publisher participant.
 * @param {readonly {agentName: string, metadata?: string}[]} dispatches
 * @param {{roomName: string, ownerId: string, trackUrl: string, volume: number}} request
 * @param {number} nowMs
 * @returns {string|null}
 */
export function pendingAudioCommandId(dispatches, request, nowMs = Date.now()) {
  for (const item of dispatches) {
    if (item.agentName !== 'ecocast-background-audio') continue;
    try {
      const meta = JSON.parse(item.metadata ?? '{}');
      if (meta === null || typeof meta !== 'object' || Array.isArray(meta)) continue;
      const id = meta.command_id;
      const started = meta.started_at_ms;
      const ageMs = nowMs - started;
      if (
        meta.room_id === request.roomName &&
        meta.owner_id === request.ownerId &&
        meta.url === request.trackUrl &&
        meta.volume === request.volume &&
        typeof id === 'string' && id.length > 0 && id.length <= 128 &&
        typeof started === 'number' && Number.isSafeInteger(started) &&
        ageMs >= 0 && ageMs <= PENDING_DISPATCH_MAX_AGE_MS
      ) return id;
    } catch {
      // Ignore invalid metadata and let the caller replace the dispatch.
    }
  }
  return null;
}

import {
  AudioFrame,
  AudioSource,
  LocalAudioTrack,
  Room,
  TrackPublishOptions,
  TrackSource,
  dispose,
} from "@livekit/rtc-node";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import { AccessToken } from "livekit-server-sdk";
import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";

const SAMPLE_RATE = 48_000;
const CHANNELS = 1;
const FRAME_SAMPLES = 480; // 10 ms at 48 kHz
const FRAME_BYTES = FRAME_SAMPLES * 2;
const SILENCE = new Int16Array(FRAME_SAMPLES);
const POLL_INTERVAL_MS = positiveInt(process.env.POLL_INTERVAL_MS, 1500);

function positiveInt(value: string | undefined, fallback: number): number {
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed >= 250 ? Math.floor(parsed) : fallback;
}

function requiredEnv(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`Missing required environment variable: ${name}`);
  return value;
}

const supabaseUrl = requiredEnv("SUPABASE_URL");
const supabaseServiceRoleKey = requiredEnv("SUPABASE_SERVICE_ROLE_KEY");
const livekitUrl = requiredEnv("LIVEKIT_URL");
const livekitApiKey = requiredEnv("LIVEKIT_API_KEY");
const livekitApiSecret = requiredEnv("LIVEKIT_API_SECRET");
const allowedHosts = new Set(
  (process.env.AUDIO_ALLOWED_HOSTS ?? "")
    .split(",")
    .map((host) => host.trim().toLowerCase())
    .filter(Boolean),
);
allowedHosts.add(new URL(supabaseUrl).hostname.toLowerCase());

const supabase: SupabaseClient = createClient(supabaseUrl, supabaseServiceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

type RoomAudioConfig = {
  id: string;
  status: string;
  url: string | null;
  volume: number;
  playing: boolean;
};

function validateAudioUrl(raw: string): string {
  const url = new URL(raw);
  if (url.protocol !== "https:") {
    throw new Error("Background audio URLs must use HTTPS.");
  }
  if (!allowedHosts.has(url.hostname.toLowerCase())) {
    throw new Error(`Audio host is not allowlisted: ${url.hostname}`);
  }
  return url.toString();
}

const delay = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

class RoomMusicSession {
  private readonly roomId: string;
  private readonly room = new Room();
  private source!: AudioSource;
  private track!: LocalAudioTrack;
  private child: ChildProcessWithoutNullStreams | undefined;
  private pumpTask: Promise<void> | undefined;
  private stopped = false;
  private playing = false;
  private volume: number;
  private positionSeconds = 0;
  private currentUrl: string;
  private connected = false;

  constructor(config: RoomAudioConfig) {
    this.roomId = config.id;
    this.currentUrl = validateAudioUrl(config.url!);
    this.volume = clampVolume(config.volume);
    this.playing = config.playing;
  }

  get url(): string {
    return this.currentUrl;
  }

  async start(): Promise<void> {
    const token = new AccessToken(livekitApiKey, livekitApiSecret, {
      identity: `ecocast-music-${this.roomId}`,
      name: "EcoCast Background Audio",
      ttl: "24h",
    });
    token.addGrant({
      roomJoin: true,
      room: this.roomId,
      canPublish: true,
      canSubscribe: false,
      canPublishData: false,
    });

    await this.room.connect(livekitUrl, await token.toJwt(), {
      autoSubscribe: false,
      dynacast: true,
    });
    this.connected = true;

    this.source = new AudioSource(SAMPLE_RATE, CHANNELS);
    this.track = LocalAudioTrack.createAudioTrack("background-music", this.source);
    const options = new TrackPublishOptions();
    options.source = TrackSource.SOURCE_MICROPHONE;
    await this.room.localParticipant.publishTrack(this.track, options);

    this.pumpTask = this.pump();
    console.info(`[music] Published room track for ${this.roomId}`);
  }

  apply(config: RoomAudioConfig): void {
    this.volume = clampVolume(config.volume);
    if (this.playing !== config.playing) {
      this.playing = config.playing;
      if (!this.playing) this.stopDecoder();
    }
  }

  private stopDecoder(): void {
    if (this.child && !this.child.killed) this.child.kill("SIGTERM");
  }

  private async pump(): Promise<void> {
    while (!this.stopped) {
      if (!this.playing) {
        await this.source.captureFrame(
          new AudioFrame(SILENCE, SAMPLE_RATE, CHANNELS, FRAME_SAMPLES),
        );
        await delay(10);
        continue;
      }

      try {
        await this.playOnePass();
      } catch (error) {
        if (!this.stopped && this.playing) {
          console.error(`[music] Decoder error for ${this.roomId}:`, error);
          await delay(1000);
        }
      }
      if (this.playing && !this.stopped) {
        // The source ended: loop the track from the beginning.
        this.positionSeconds = 0;
      }
    }
  }

  private async playOnePass(): Promise<void> {
    const seek = Math.max(0, this.positionSeconds);
    const child = spawn(
      "ffmpeg",
      [
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-re",
        ...(seek > 0.1 ? ["-ss", seek.toFixed(2)] : []),
        "-i",
        this.currentUrl,
        "-vn",
        "-ac",
        String(CHANNELS),
        "-ar",
        String(SAMPLE_RATE),
        "-f",
        "s16le",
        "pipe:1",
      ],
      { stdio: ["pipe", "pipe", "pipe"] },
    );
    this.child = child;
    child.stderr.on("data", (chunk: Buffer) => {
      const message = chunk.toString().trim();
      if (message) console.warn(`[music] ffmpeg ${this.roomId}: ${message}`);
    });

    let pending = Buffer.alloc(0);
    try {
      for await (const chunkValue of child.stdout) {
        if (this.stopped || !this.playing) break;
        const chunk = Buffer.isBuffer(chunkValue) ? chunkValue : Buffer.from(chunkValue);
        pending = pending.length === 0 ? chunk : Buffer.concat([pending, chunk]);

        while (pending.length >= FRAME_BYTES && this.playing && !this.stopped) {
          const frameBytes = pending.subarray(0, FRAME_BYTES);
          pending = pending.subarray(FRAME_BYTES);
          const samples = new Int16Array(FRAME_SAMPLES);
          const gain = this.volume;
          for (let i = 0; i < FRAME_SAMPLES; i++) {
            const scaled = Math.round(frameBytes.readInt16LE(i * 2) * gain);
            samples[i] = Math.max(-32768, Math.min(32767, scaled));
          }
          await this.source.captureFrame(
            new AudioFrame(samples, SAMPLE_RATE, CHANNELS, FRAME_SAMPLES),
          );
          this.positionSeconds += FRAME_SAMPLES / SAMPLE_RATE;
        }
      }
      if (this.playing && !this.stopped && child.exitCode !== null && child.exitCode !== 0) {
        throw new Error(`ffmpeg exited with code ${child.exitCode}`);
      }
    } finally {
      if (!child.killed) child.kill("SIGTERM");
      if (this.child === child) this.child = undefined;
    }
  }

  async close(): Promise<void> {
    this.stopped = true;
    this.playing = false;
    this.stopDecoder();
    try {
      await this.pumpTask;
    } catch {
      // Continue releasing the track and room even if decoding failed.
    }
    try {
      if (this.track) await this.track.close();
    } catch (error) {
      console.warn(`[music] Track cleanup failed for ${this.roomId}:`, error);
    }
    if (this.connected) {
      try {
        await this.room.disconnect();
      } catch (error) {
        console.warn(`[music] Room cleanup failed for ${this.roomId}:`, error);
      }
    }
  }
}

function clampVolume(value: number): number {
  return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : 0.35;
}

const sessions = new Map<string, RoomMusicSession>();

async function loadRoomConfigs(): Promise<RoomAudioConfig[]> {
  const { data, error } = await supabase
    .from("live_audio_rooms")
    .select('"Id","Status","BackgroundAudioUrl","BackgroundAudioVolume","BackgroundAudioPlaying"');
  if (error) throw error;

  return (data ?? []).map((row: Record<string, unknown>) => ({
    id: String(row["Id"] ?? ""),
    status: String(row["Status"] ?? ""),
    url: typeof row["BackgroundAudioUrl"] === "string"
      ? row["BackgroundAudioUrl"] as string
      : null,
    volume: Number(row["BackgroundAudioVolume"] ?? 0.35),
    playing: row["BackgroundAudioPlaying"] === true,
  })).filter((row: RoomAudioConfig) => row.id.length > 0);
}

async function reconcile(): Promise<void> {
  const configs = await loadRoomConfigs();
  const seen = new Set<string>();

  for (const config of configs) {
    const shouldExist = config.status.toLowerCase() === "live" && Boolean(config.url);
    if (!shouldExist) continue;
    seen.add(config.id);

    let validatedUrl: string;
    try {
      validatedUrl = validateAudioUrl(config.url!);
    } catch (error) {
      console.error(`[music] Invalid background audio URL for ${config.id}:`, error);
      const invalidSession = sessions.get(config.id);
      if (invalidSession) {
        await invalidSession.close();
        sessions.delete(config.id);
      }
      continue;
    }

    let session = sessions.get(config.id);
    if (session && session.url !== validatedUrl) {
      await session.close();
      sessions.delete(config.id);
      session = undefined;
    }

    if (!session && config.playing) {
      try {
        session = new RoomMusicSession(config);
        await session.start();
        sessions.set(config.id, session);
      } catch (error) {
        console.error(`[music] Could not publish background audio for ${config.id}:`, error);
        if (session) await session.close();
      }
    } else if (session) {
      session.apply(config);
    }
  }

  for (const [roomId, session] of sessions) {
    if (!seen.has(roomId)) {
      await session.close();
      sessions.delete(roomId);
      console.info(`[music] Stopped room publisher for ${roomId}`);
    }
  }
}

let stopping = false;
async function shutdown(signal: string): Promise<void> {
  if (stopping) return;
  stopping = true;
  console.info(`[music] Received ${signal}; cleaning up sessions`);
  await Promise.all([...sessions.values()].map((session) => session.close()));
  sessions.clear();
  await dispose();
  process.exit(0);
}

process.on("SIGINT", () => void shutdown("SIGINT"));
process.on("SIGTERM", () => void shutdown("SIGTERM"));

async function main(): Promise<void> {
  console.info("[music] EcoCast LiveKit background-audio publisher starting");
  while (!stopping) {
    try {
      await reconcile();
    } catch (error) {
      console.error("[music] Reconciliation failed:", error);
    }
    await delay(POLL_INTERVAL_MS);
  }
}

void main();

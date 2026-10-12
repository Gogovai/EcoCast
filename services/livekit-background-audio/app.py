"""EcoCast room audio publisher.

Publishes host-selected background music as a real LiveKit audio track. The
Flutter client never receives LiveKit API credentials; requests are proxied by
the authenticated Supabase Edge Function.
"""
from __future__ import annotations

import asyncio
import hmac
import ipaddress
import os
import struct
from contextlib import suppress
from urllib.parse import urlparse

from fastapi import FastAPI, Header, HTTPException
from livekit import api, rtc
from pydantic import BaseModel, Field

LIVEKIT_URL = os.environ.get("LIVEKIT_URL", "").strip()
LIVEKIT_API_KEY = os.environ.get("LIVEKIT_API_KEY", "").strip()
LIVEKIT_API_SECRET = os.environ.get("LIVEKIT_API_SECRET", "").strip()
SERVICE_SECRET = os.environ.get("ECOCAST_AUDIO_SERVICE_SECRET", "").strip()

SAMPLE_RATE = 48_000
CHANNELS = 2
FRAME_BYTES = 19_200  # 100 ms of 48 kHz, signed 16-bit stereo PCM.

app = FastAPI(title="EcoCast LiveKit Background Audio", version="1.0.0")
_workers: dict[str, "RoomAudioWorker"] = {}
_workers_lock = asyncio.Lock()


class AudioCommand(BaseModel):
    url: str | None = None
    volume: float = Field(default=0.35, ge=0.0, le=1.0)
    playing: bool = False


def _validate_media_url(value: str) -> str:
    parsed = urlparse(value)
    if parsed.scheme != "https" or not parsed.hostname:
        raise HTTPException(400, "Background audio must use an HTTPS URL")
    host = parsed.hostname.lower().rstrip(".")
    if host in {"localhost", "localhost.localdomain"} or host.endswith(".local"):
        raise HTTPException(400, "Private media hosts are not allowed")
    try:
        address = ipaddress.ip_address(host)
        if not address.is_global:
            raise HTTPException(400, "Private media hosts are not allowed")
    except ValueError:
        pass
    return value


def _scale_pcm(data: bytes, volume: float) -> bytearray:
    if volume >= 0.999:
        return bytearray(data)
    sample_count = len(data) // 2
    samples = struct.unpack("<" + "h" * sample_count, data[: sample_count * 2])
    scaled = (max(-32768, min(32767, int(sample * volume))) for sample in samples)
    return bytearray(struct.pack("<" + "h" * sample_count, *scaled))


class RoomAudioWorker:
    def __init__(self, room_name: str) -> None:
        self.room_name = room_name
        self.room: rtc.Room | None = None
        self.source: rtc.AudioSource | None = None
        self.track: rtc.LocalAudioTrack | None = None
        self.decoder: asyncio.subprocess.Process | None = None
        self.play_task: asyncio.Task[None] | None = None
        self.url: str | None = None
        self.volume = 0.35
        self._lock = asyncio.Lock()

    async def play(self, url: str, volume: float) -> None:
        async with self._lock:
            if self.url == url and self.room is not None and self.play_task is not None:
                self.volume = volume
                return
            await self._stop_locked()
            self.volume = volume
            self.url = url
            await self._connect_locked()
            self.play_task = asyncio.create_task(self._stream_loop())

    async def stop(self) -> None:
        async with self._lock:
            await self._stop_locked()

    async def _connect_locked(self) -> None:
        if not all((LIVEKIT_URL, LIVEKIT_API_KEY, LIVEKIT_API_SECRET)):
            raise RuntimeError("LiveKit credentials are not configured")
        token = (
            api.AccessToken(LIVEKIT_API_KEY, LIVEKIT_API_SECRET)
            .with_identity(f"ecocast-music-{self.room_name}")
            .with_name("EcoCast Background Music")
            .with_grants(
                api.VideoGrants(
                    room_join=True,
                    room=self.room_name,
                    can_publish=True,
                    can_subscribe=False,
                    can_publish_data=False,
                )
            )
            .to_jwt()
        )
        room = rtc.Room()
        await room.connect(LIVEKIT_URL, token)
        source = rtc.AudioSource(SAMPLE_RATE, CHANNELS)
        track = rtc.LocalAudioTrack.create_audio_track("background-music", source)
        await room.local_participant.publish_track(
            track,
            rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE),
        )
        self.room, self.source, self.track = room, source, track

    async def _stream_loop(self) -> None:
        while self.url and self.source:
            try:
                self.decoder = await asyncio.create_subprocess_exec(
                    "ffmpeg",
                    "-hide_banner",
                    "-loglevel", "error",
                    "-nostdin",
                    "-protocol_whitelist", "https,tls,tcp,crypto,pipe",
                    "-re",
                    "-stream_loop", "-1",
                    "-i", self.url,
                    "-vn",
                    "-f", "s16le",
                    "-acodec", "pcm_s16le",
                    "-ar", str(SAMPLE_RATE),
                    "-ac", str(CHANNELS),
                    "pipe:1",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                assert self.decoder.stdout is not None
                while self.url and self.source:
                    try:
                        chunk = await self.decoder.stdout.readexactly(FRAME_BYTES)
                    except asyncio.IncompleteReadError as error:
                        chunk = error.partial
                    if not chunk:
                        stderr = b""
                        if self.decoder.stderr:
                            stderr = await self.decoder.stderr.read(4096)
                        raise RuntimeError(
                            "Audio decoder ended unexpectedly: "
                            + stderr.decode("utf-8", errors="replace")[:300]
                        )
                    if len(chunk) < FRAME_BYTES:
                        chunk += bytes(FRAME_BYTES - len(chunk))
                    frame = rtc.AudioFrame(
                        data=_scale_pcm(chunk, self.volume),
                        sample_rate=SAMPLE_RATE,
                        num_channels=CHANNELS,
                        samples_per_channel=FRAME_BYTES // (CHANNELS * 2),
                    )
                    await self.source.capture_frame(frame)
            except asyncio.CancelledError:
                raise
            except Exception as error:
                # Do not hot-loop on invalid or inaccessible URLs.
                print(f"[background-audio] room={self.room_name}: {error}", flush=True)
                await asyncio.sleep(2)
            finally:
                if self.decoder and self.decoder.returncode is None:
                    self.decoder.terminate()
                    with suppress(Exception):
                        await asyncio.wait_for(self.decoder.wait(), timeout=2)
                self.decoder = None
                if self.url and self.source:
                    await asyncio.sleep(1)

    async def _stop_locked(self) -> None:
        self.url = None
        task, self.play_task = self.play_task, None
        if task and task is not asyncio.current_task():
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task
        decoder, self.decoder = self.decoder, None
        if decoder and decoder.returncode is None:
            decoder.terminate()
            with suppress(Exception):
                await asyncio.wait_for(decoder.wait(), timeout=2)
        room, self.room = self.room, None
        source, self.source = self.source, None
        self.track = None
        if room:
            with suppress(Exception):
                await room.disconnect()
        if source:
            with suppress(Exception):
                await source.aclose()


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/rooms/{room_name}/background-audio")
async def update_background_audio(
    room_name: str,
    command: AudioCommand,
    x_ecocast_audio_secret: str | None = Header(default=None),
) -> dict[str, str]:
    if not SERVICE_SECRET or not x_ecocast_audio_secret or not hmac.compare_digest(
        x_ecocast_audio_secret, SERVICE_SECRET
    ):
        raise HTTPException(401, "Unauthorized")
    if not room_name or len(room_name) > 128:
        raise HTTPException(400, "Invalid room id")

    async with _workers_lock:
        worker = _workers.get(room_name)
        if command.playing:
            if not command.url:
                raise HTTPException(400, "url is required when playing background audio")
            url = _validate_media_url(command.url)
            if worker is None:
                worker = RoomAudioWorker(room_name)
                _workers[room_name] = worker
            try:
                await worker.play(url, command.volume)
            except Exception as error:
                _workers.pop(room_name, None)
                with suppress(Exception):
                    await worker.stop()
                raise HTTPException(502, f"Could not publish room audio: {error}") from error
            return {"status": "playing"}

        if worker is not None:
            await worker.stop()
            _workers.pop(room_name, None)
        return {"status": "stopped"}


@app.on_event("shutdown")
async def shutdown_workers() -> None:
    async with _workers_lock:
        workers = list(_workers.values())
        _workers.clear()
    await asyncio.gather(*(worker.stop() for worker in workers), return_exceptions=True)

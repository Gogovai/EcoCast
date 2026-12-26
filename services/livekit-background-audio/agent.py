"""EcoCast LiveKit Agent that publishes host-selected music as a room track.

The worker accepts only signed control commands from the Supabase Edge Function.
Tracks are downloaded from EcoCast's public Supabase audio bucket before decoding,
so arbitrary remote URLs cannot be used as a server-side request primitive.
"""
import asyncio
import hashlib
import hmac
import json
import logging
import math
import os
import tempfile
import re
import time
from collections.abc import AsyncIterator
from contextlib import aclosing
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Awaitable, Callable
from urllib.parse import unquote, urlsplit

import httpx
import numpy as np
from livekit import rtc
from livekit.agents import AgentServer, JobContext, cli, BackgroundAudioPlayer
from livekit.agents.utils.audio import audio_frames_from_file

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("ecocast-background-audio")
server = AgentServer()

MAX_TRACK_BYTES = 500 * 1024 * 1024
PART_BYTES = 5 * 1024 * 1024
ALLOWED_SUPABASE_HOST = "rxhtbajuimtfnjbqhfji.supabase.co"
ALLOWED_EXTENSIONS = {".mp3", ".wav", ".m4a", ".aac", ".ogg"}
ALLOWED_CONTENT_TYPES = {
    "audio/mpeg", "audio/mp3", "audio/wav", "audio/x-wav", "audio/mp4",
    "audio/aac", "audio/ogg", "application/octet-stream",
}


def _decode_packet(packet: Any) -> dict[str, Any] | None:
    # LiveKit's Room "data_received" event passes the payload bytes as the
    # first argument (followed by participant, kind, and topic), not a
    # DataPacket object with a .data attribute.
    raw = getattr(packet, "data", packet)
    try:
        if isinstance(raw, bytes):
            raw = raw.decode("utf-8")
        if not isinstance(raw, str):
            return None
        value = json.loads(raw)
        return value if isinstance(value, dict) else None
    except (UnicodeDecodeError, json.JSONDecodeError, TypeError):
        return None


def _publisher_metadata(audio_state: str, command_id: str | None = None) -> dict[str, str]:
    metadata = {
        "ecocast_role": "background_audio_publisher",
        "ecocast_audio_state": audio_state,
    }
    if command_id:
        metadata["ecocast_command_id"] = command_id
    return metadata


async def _set_publisher_state(
    room: Any, audio_state: str, command_id: str | None = None
) -> None:
    await room.local_participant.set_metadata(
        json.dumps(_publisher_metadata(audio_state, command_id))
    )


async def _announce_audio_publisher(
    room: Any, handler: Any, command_id: str | None = None
) -> None:
    """Register command handling before exposing confirmed playback as ready."""
    room.on("data_received", handler)
    await _set_publisher_state(room, "playing", command_id)


def _wrap_async_data_handler(
    handler: Callable[..., Awaitable[None]],
    pending_tasks: set[asyncio.Task[None]],
) -> Callable[..., None]:
    """LiveKit Room.on rejects coroutine callbacks; schedule work synchronously.

    Retain spawned tasks until completion, and allow the entrypoint to cancel
    them before closing the room/player. Never pass `async def` to Room.on.
    """
    def on_data_received(packet: Any, *args: Any) -> None:
        task = asyncio.create_task(handler(packet, *args))
        pending_tasks.add(task)
        task.add_done_callback(pending_tasks.discard)

    return on_data_received


def _decode_signed_command(packet: Any, secret: str) -> dict[str, Any] | None:
    """Verify a server-signed envelope before trusting a room data packet."""
    envelope = _decode_packet(packet)
    if not envelope or envelope.get("type") != "ecocast.background_audio_command":
        return None
    payload = envelope.get("payload")
    signature = envelope.get("signature")
    if not isinstance(payload, str) or not isinstance(signature, str) or not secret:
        return None
    expected = hmac.new(secret.encode("utf-8"), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, signature):
        return None
    try:
        command = json.loads(payload)
    except json.JSONDecodeError:
        return None
    if not isinstance(command, dict) or command.get("type") != "ecocast.background_audio":
        return None
    issued_at = command.get("issued_at")
    command_id = command.get("command_id")
    if not isinstance(issued_at, int) or abs(int(time.time()) - issued_at) > 60:
        return None
    if not isinstance(command_id, str) or not command_id or len(command_id) > 128:
        return None
    room_name = command.get("room_name")
    if not isinstance(room_name, str) or not room_name or len(room_name) > 256:
        return None
    action = command.get("action")
    if action not in {"play", "pause", "volume"}:
        return None
    if action in {"play", "volume"}:
        try:
            volume = float(command.get("volume"))
        except (TypeError, ValueError):
            return None
        if not math.isfinite(volume) or not 0.0 <= volume <= 1.0:
            return None
    if action in {"play", "volume"} and not _is_allowed_audio_url(command.get("url")):
        return None
    return command


def _is_allowed_audio_url(value: Any) -> bool:
    if not isinstance(value, str):
        return False
    try:
        parsed = urlsplit(value)
        hostname = (parsed.hostname or "").lower()
        path = unquote(parsed.path)
        return (
            parsed.scheme == "https"
            and hostname == ALLOWED_SUPABASE_HOST
            and parsed.username is None
            and parsed.password is None
            and parsed.port in (None, 443)
            and path.startswith("/storage/v1/object/public/audio/")
            and not any(part in {".", ".."} for part in path.split("/"))
            and Path(path).suffix.lower() in ALLOWED_EXTENSIONS
        )
    except ValueError:
        return False


def _can_reuse_audio_file(requested_url: str, current_url: str, path: str | None) -> bool:
    """Avoid downloading a cached track again on pause/resume or repeat play."""
    return requested_url == current_url and bool(path) and os.path.isfile(path)


def _parts(url: str):
    """Derive sibling keys locally. Never fetch alternate hosts or user manifests."""
    match = re.fullmatch(
        r"(https://rxhtbajuimtfnjbqhfji[.]supabase[.]co/storage/v1/object/public/audio/"
        r"[a-f0-9-]{36}/bg-music/[1-9][0-9]{0,14}/[a-f0-9-]{36}_)([1-9][0-9]{0,8})_0([.](?:mp3|aac|ogg|wav|m4a))", url)
    if not match:
        yield url, None
        return
    base, size, ext = match.groups()
    total = int(size)
    if total > MAX_TRACK_BYTES:
        raise ValueError("Track exceeds 500 MB")
    for i, offset in enumerate(range(0, total, PART_BYTES)):
        yield f"{base}{size}_{i}{ext}", min(PART_BYTES, total - offset)


async def _download_audio(url: str) -> str:
    """Download a bounded public audio object to a local file for PyAV."""
    if not _is_allowed_audio_url(url):
        raise ValueError("Audio URL must point to EcoCast's public Supabase audio bucket.")
    suffix = Path(urlsplit(url).path).suffix.lower()
    fd, path = tempfile.mkstemp(prefix="ecocast-background-", suffix=suffix)
    total = 0
    try:
        # Open the descriptor before any network I/O so every error path closes it.
        with os.fdopen(fd, "wb") as output:
            async with httpx.AsyncClient(timeout=20.0, follow_redirects=False) as client:
                for part_url, expected in _parts(url):
                    before = total
                    async with client.stream("GET", part_url) as response:
                        if 300 <= response.status_code < 400:
                            raise ValueError("Audio storage redirects are not allowed.")
                        response.raise_for_status()
                        content_type = response.headers.get("content-type", "").split(";", 1)[0].strip().lower()
                        if content_type and content_type not in ALLOWED_CONTENT_TYPES:
                            raise ValueError("The selected file is not a supported audio type.")
                        declared_length = response.headers.get("content-length")
                        if declared_length:
                            try:
                                declared_size = int(declared_length)
                            except ValueError as error:
                                raise ValueError("Invalid audio content length.") from error
                            if declared_size > MAX_TRACK_BYTES - total:
                                raise ValueError("Background audio exceeds the 500 MB limit.")
                        async for chunk in response.aiter_bytes():
                            total += len(chunk)
                            if total > MAX_TRACK_BYTES or (expected is not None and total - before > expected):
                                raise ValueError("Background audio exceeds the 500 MB limit.")
                            output.write(chunk)
                    if expected is not None and total - before != expected:
                        raise ValueError("Incomplete music upload")
        if total == 0:
            raise ValueError("The selected audio file is empty.")
        return path
    except BaseException:
        # Task cancellation must also release partially downloaded music.
        try:
            os.unlink(path)
        except OSError:
            pass
        raise

@dataclass
class PlaybackSettings:
    volume: float
    command_id: str | None


async def _music_frames(path: str, settings: PlaybackSettings) -> AsyncIterator[rtc.AudioFrame]:
    while True:
        decoded_audio = False
        async with aclosing(audio_frames_from_file(path)) as frames:
            async for frame in frames:
                decoded_audio = True
                volume = settings.volume
                if volume == 1:
                    yield frame
                    continue
                samples = (np.asarray(frame.data) * volume).astype(np.int16)
                yield rtc.AudioFrame(
                    samples.tobytes(), frame.sample_rate, frame.num_channels,
                    frame.samples_per_channel,
                )
        if not decoded_audio:
            raise ValueError("The background music file contains no decodable audio")


@server.rtc_session(agent_name="ecocast-background-audio")
async def entrypoint(ctx: JobContext) -> None:
    try:
        metadata = json.loads(ctx.job.metadata or "{}")
    except json.JSONDecodeError:
        logger.error("Refusing malformed background audio dispatch metadata")
        return
    initial_url = metadata.get("url")
    owner_id = metadata.get("owner_id")
    room_name = metadata.get("room_id")
    initial_command_id = metadata.get("command_id")
    if not isinstance(initial_command_id, str) or not initial_command_id:
        initial_command_id = None
    control_secret = os.environ.get("ECOCAST_AUDIO_CONTROL_SECRET") or os.environ.get("LIVEKIT_API_SECRET", "")
    try:
        initial_volume = float(metadata.get("volume", 0.35))
    except (TypeError, ValueError):
        initial_volume = 0.35
    if not _is_allowed_audio_url(initial_url):
        logger.error("Refusing invalid initial background audio URL")
        return
    if not isinstance(owner_id, str) or not owner_id:
        logger.error("Refusing background audio dispatch without a room owner")
        return
    if not isinstance(room_name, str) or not room_name:
        logger.error("Refusing background audio dispatch without a room name")
        return
    if not control_secret:
        logger.error("Background audio signing key is unavailable; refusing unsigned room controls")
        return

    # Join the room before network I/O. A slow Storage download must not leave
    # the dispatched LiveKit job waiting outside its room-connect lifecycle.
    # Report a precise startup failure in worker logs and clean up temporary
    # files on every failure path.
    initial_path: str | None = None
    current_path: str | None = None
    current_url = initial_url
    player = None
    playback = None
    playback_task = None
    command_tasks: set[asyncio.Task[None]] = set()
    disconnected = asyncio.Event()

    def on_disconnected(_: rtc.DisconnectReason) -> None:
        disconnected.set()

    ctx.room.on("disconnected", on_disconnected)
    try:
        await ctx.connect()
        try:
            initial_path = await _download_audio(initial_url)
        except Exception:
            logger.exception("Could not download initial background audio track")
            await _set_publisher_state(ctx.room, "error", initial_command_id)
            return
        current_path = initial_path

        player = BackgroundAudioPlayer()
        await player.start(room=ctx.room)
        settings = PlaybackSettings(max(0.0, min(1.0, initial_volume)), initial_command_id)
        playback = player.play(_music_frames(initial_path, settings))
        playback_task = asyncio.create_task(
            _wait_for_playback(playback, ctx.room, settings)
        )
        # Give the decoder a short window to fail before the Edge Function
        # receives a "playing" acknowledgement. A published track alone is
        # not evidence that the selected audio is actually being rendered.
        await asyncio.sleep(0.75)
        if playback_task.done():
            raise RuntimeError("Background audio playback ended during startup")

        seen_command_ids: set[str] = set()
        command_lock = asyncio.Lock()

        async def apply_command(packet: Any, *_: Any) -> None:
            # LiveKit may deliver several room-data callbacks concurrently.
            # Serialize state transitions so two play commands cannot race
            # while replacing the active track or deleting temporary files.
            async with command_lock:
                await _apply_command_serial(packet)

        async def _apply_command_serial(packet: Any) -> None:
            nonlocal playback, playback_task, current_path, current_url, settings
            command = _decode_signed_command(packet, control_secret)
            if (
                not command
                or command.get("requested_by") != owner_id
                or command.get("room_name") != room_name
            ):
                return
            command_id = command["command_id"]
            if command_id in seen_command_ids:
                logger.warning("Ignored replayed background-audio command")
                return
            seen_command_ids.add(command_id)
            if len(seen_command_ids) > 4096:
                seen_command_ids.clear()
                seen_command_ids.add(command_id)
            action = command.get("action")
            if action == "pause":
                if playback_task is not None:
                    playback_task.cancel()
                    await asyncio.gather(playback_task, return_exceptions=True)
                playback.stop()
                await _set_publisher_state(ctx.room, "paused", command_id)
                logger.info("Background audio paused")
                return
            url = command["url"]
            volume = float(command["volume"])
            if (
                action == "volume" and url == current_url
                and playback_task is not None and not playback_task.done()
            ):
                # Scale subsequent frames on the current track without seeking.
                settings.volume = volume
                settings.command_id = command_id
                await _set_publisher_state(ctx.room, "playing", command_id)
                logger.info("Background audio volume updated")
                return
            # The saved room state can lag the worker after a disconnect. A
            # volume command for a paused or different track restores playback.
            try:
                new_path = (
                    current_path
                    if _can_reuse_audio_file(url, current_url, current_path)
                    else await _download_audio(url)
                )
            except Exception:
                logger.exception("Could not load requested background audio")
                await _set_publisher_state(ctx.room, "error", command_id)
                return
            if playback_task is not None:
                playback_task.cancel()
                await asyncio.gather(playback_task, return_exceptions=True)
            playback.stop()
            settings = PlaybackSettings(volume, command_id)
            playback = player.play(_music_frames(new_path, settings))
            playback_task = asyncio.create_task(
                _wait_for_playback(playback, ctx.room, settings)
            )
            await asyncio.sleep(0.75)
            if playback_task.done():
                if new_path != current_path:
                    try:
                        os.unlink(new_path)
                    except OSError:
                        pass
                await _set_publisher_state(ctx.room, "error", command_id)
                logger.error("Requested background audio failed during startup")
                return
            await _set_publisher_state(ctx.room, "playing", command_id)
            old_path = current_path
            current_path = new_path
            current_url = url
            if old_path != new_path:
                try:
                    os.unlink(old_path)
                except OSError:
                    pass
            logger.info("Background audio updated")

        # The Edge Function treats this metadata as proof that the worker is
        # ready to receive targeted volume/play commands.
        await _announce_audio_publisher(
            ctx.room,
            _wrap_async_data_handler(apply_command, command_tasks),
            initial_command_id,
        )
        await disconnected.wait()
    finally:
        ctx.room.off("disconnected", on_disconnected)
        # Cancel in-flight signed commands before tearing down the player and
        # unlinking temporary audio files. Otherwise late callbacks can race
        # with cleanup and publish stale state.
        for task in tuple(command_tasks):
            task.cancel()
        if command_tasks:
            await asyncio.gather(*command_tasks, return_exceptions=True)
        if playback_task is not None:
            playback_task.cancel()
            await asyncio.gather(playback_task, return_exceptions=True)
        if playback is not None:
            playback.stop()
        if player is not None:
            await player.aclose()
        for temporary_path in {path for path in (initial_path, current_path) if path}:
            try:
                os.unlink(temporary_path)
            except OSError:
                pass

async def _wait_for_playback(
    handle: Any, room: Any, settings: PlaybackSettings
) -> None:
    try:
        await handle
    except asyncio.CancelledError:
        raise
    except Exception:
        logger.exception("Background audio playback failed")
        try:
            await _set_publisher_state(room, "error", settings.command_id)
        except Exception:
            logger.exception("Could not report background audio playback failure")
    else:
        # Looping playback should not end unless it was intentionally stopped.
        logger.error("Background audio playback ended unexpectedly")
        try:
            await _set_publisher_state(room, "error", settings.command_id)
        except Exception:
            logger.exception("Could not report ended background audio playback")


if __name__ == "__main__":
    cli.run_app(server)

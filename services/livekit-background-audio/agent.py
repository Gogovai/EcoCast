"""EcoCast LiveKit Agent that publishes host-selected music as a room track.

Run as a LiveKit Agents worker with agent name ecocast-background-audio.
The audio track is separate from speakers' microphones, so every listener hears
it through LiveKit rather than through local just_audio playback.
"""
import asyncio
import json
import logging
from typing import Any

from livekit import agents, rtc
from livekit.agents import AgentServer, JobContext, cli, BackgroundAudioPlayer, AudioConfig

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("ecocast-background-audio")
server = AgentServer()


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


@server.rtc_session(agent_name="ecocast-background-audio")
async def entrypoint(ctx: JobContext) -> None:
    metadata = json.loads(ctx.job.metadata or "{}")
    initial_url = metadata.get("url")
    initial_volume = float(metadata.get("volume", 0.35))
    if not isinstance(initial_url, str) or not initial_url.startswith("https://"):
        logger.error("Refusing invalid initial background audio URL")
        return

    await ctx.connect()
    await ctx.room.local_participant.set_metadata(
        json.dumps({"ecocast_role": "background_audio_publisher"})
    )

    player = BackgroundAudioPlayer()
    await player.start(room=ctx.room)
    playback = player.play(AudioConfig(initial_url, volume=max(0.0, min(1.0, initial_volume))), loop=True)
    playback_task = asyncio.create_task(_wait_for_playback(playback))
    stopped = asyncio.Event()

    async def apply_command(packet: Any, *_: Any) -> None:
        nonlocal playback, playback_task
        command = _decode_packet(packet)
        if not command or command.get("type") != "ecocast.background_audio":
            return
        action = command.get("action")
        if action == "pause":
            playback.stop()
            logger.info("Background audio paused")
            return
        if action != "play":
            return
        url = command.get("url")
        try:
            volume = float(command.get("volume", 0.35))
        except (TypeError, ValueError):
            return
        if not isinstance(url, str) or not url.startswith("https://"):
            logger.warning("Ignored invalid background audio command URL")
            return
        playback.stop()
        playback = player.play(AudioConfig(url, volume=max(0.0, min(1.0, volume))), loop=True)
        playback_task.cancel()
        playback_task = asyncio.create_task(_wait_for_playback(playback))
        logger.info("Background audio updated")

    ctx.room.on("data_received", apply_command)
    try:
        await ctx.wait_for_disconnect()
    finally:
        stopped.set()
        playback.stop()
        playback_task.cancel()
        await player.aclose()


async def _wait_for_playback(handle: Any) -> None:
    try:
        await handle
    except asyncio.CancelledError:
        raise
    except Exception:
        logger.exception("Background audio playback failed")


if __name__ == "__main__":
    cli.run_app(server)

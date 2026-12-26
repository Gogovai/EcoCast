import asyncio
import hashlib
import hmac
import inspect
import json
import unittest
import time
import os
import tempfile
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock, patch

from livekit import rtc

from agent import PlaybackSettings, _announce_audio_publisher, _can_reuse_audio_file, _decode_packet, _decode_signed_command, _is_allowed_audio_url, _music_frames, _publisher_metadata, _wrap_async_data_handler, entrypoint


class _FakeLocalParticipant:
    def __init__(self, events):
        self.events = events

    async def set_metadata(self, metadata):
        self.events.append(("metadata", json.loads(metadata)))


class _FakeRoom:
    def __init__(self, events):
        self.events = events
        self.local_participant = _FakeLocalParticipant(events)

    def on(self, event_name, handler):
        # The real LiveKit EventEmitter forbids registering coroutine callbacks.
        if inspect.iscoroutinefunction(handler):
            raise ValueError("Cannot register an async callback with .on()")
        self.events.append(("handler", event_name, handler))

    def off(self, event_name, handler):
        self.events.append(("unregistered", event_name, handler))


class PublisherStartupTests(unittest.IsolatedAsyncioTestCase):
    async def test_publisher_stays_running_until_room_disconnects(self):
        events = []
        room = _FakeRoom(events)
        metadata = {
            "url": "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/test/song.mp3",
            "owner_id": "test-owner",
            "room_id": "test-room",
            "command_id": "test-command",
        }
        context = SimpleNamespace(
            room=room,
            job=SimpleNamespace(metadata=json.dumps(metadata)),
            connect=AsyncMock(),
        )
        started = asyncio.Event()
        pending_playback = asyncio.get_running_loop().create_future()
        pending_playback.stop = Mock()
        player = SimpleNamespace(
            start=AsyncMock(),
            aclose=AsyncMock(),
            play=Mock(return_value=pending_playback),
        )
        announce = _announce_audio_publisher

        async def announce_started(*args):
            await announce(*args)
            started.set()

        with tempfile.TemporaryDirectory() as directory:
            track = os.path.join(directory, "song.mp3")
            with open(track, "wb"):
                pass
            with (
                patch.dict(os.environ, {"ECOCAST_AUDIO_CONTROL_SECRET": "test-secret", "LIVEKIT_API_SECRET": "different-livekit-secret"}),
                patch("agent._download_audio", new=AsyncMock(return_value=track)),
                patch("agent.BackgroundAudioPlayer", return_value=player),
                patch("agent._announce_audio_publisher", new=announce_started),
            ):
                session = asyncio.create_task(entrypoint(context))
                try:
                    await asyncio.wait_for(started.wait(), timeout=3)
                    self.assertFalse(session.done())
                    handler = next(event[2] for event in events if event[:2] == ("handler", "data_received"))
                    payload = json.dumps({
                        "type": "ecocast.background_audio",
                        "action": "volume",
                        "url": metadata["url"],
                        "volume": 0.2,
                        "requested_by": metadata["owner_id"],
                        "room_name": metadata["room_id"],
                        "issued_at": int(time.time()),
                        "command_id": "test-volume",
                    })
                    handler(json.dumps({
                        "type": "ecocast.background_audio_command",
                        "payload": payload,
                        "signature": hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest(),
                    }).encode())
                    await asyncio.sleep(0)
                    self.assertIn(("metadata", _publisher_metadata("playing", "test-volume")), events)
                    player.play.assert_called_once()
                    disconnect = next(event[2] for event in events if event[:2] == ("handler", "disconnected"))
                    disconnect(None)
                    await asyncio.wait_for(session, timeout=3)
                finally:
                    if not session.done():
                        session.cancel()
                        await asyncio.gather(session, return_exceptions=True)
            self.assertFalse(os.path.exists(track))
        self.assertIn(("unregistered", "disconnected", disconnect), events)
        player.aclose.assert_awaited_once()

    async def test_command_handler_is_registered_before_publisher_is_advertised(self):
        events = []
        room = _FakeRoom(events)
        handler = lambda *_: None

        await _announce_audio_publisher(room, handler, command_id="command-1")

        self.assertEqual(events[0], ("handler", "data_received", handler))
        self.assertEqual(events[1][0], "metadata")
        self.assertEqual(
            events[1][1],
            {
                "ecocast_role": "background_audio_publisher",
                "ecocast_audio_state": "playing",
                "ecocast_command_id": "command-1",
            },
        )

    async def test_room_data_handler_is_sync_and_schedules_async_commands(self):
        events = []
        room = _FakeRoom(events)
        received = []
        pending = set()

        async def handle(packet, *_args):
            received.append(packet)

        callback = _wrap_async_data_handler(handle, pending)
        self.assertFalse(inspect.iscoroutinefunction(callback))
        await _announce_audio_publisher(room, callback, "startup-command")
        callback(b"hello")
        await asyncio.sleep(0)
        self.assertEqual(received, [b"hello"])
        await asyncio.sleep(0)
        self.assertFalse(pending)

    def test_publisher_metadata_reports_state_and_command_ack(self):
        self.assertEqual(
            _publisher_metadata("error", "command-2"),
            {
                "ecocast_role": "background_audio_publisher",
                "ecocast_audio_state": "error",
                "ecocast_command_id": "command-2",
            },
        )
        self.assertEqual(
            _publisher_metadata("paused"),
            {
                "ecocast_role": "background_audio_publisher",
                "ecocast_audio_state": "paused",
            },
        )


class MusicFrameTests(unittest.IsolatedAsyncioTestCase):
    async def test_volume_scales_current_decoder_without_restarting_track(self):
        decodes = []

        async def decode(path):
            decodes.append(path)
            for level in (1200, 2000, 3000):
                yield rtc.AudioFrame(level.to_bytes(2, "little", signed=True), 48000, 1, 1)

        settings = PlaybackSettings(1.0, "initial")
        with patch("agent.audio_frames_from_file", decode):
            frames = _music_frames("track.wav", settings)
            try:
                self.assertEqual(list((await anext(frames)).data), [1200])
                settings.volume = 0.5
                self.assertEqual(list((await anext(frames)).data), [1000])
                settings.volume = 0.0
                self.assertEqual(list((await anext(frames)).data), [0])
                self.assertEqual(decodes, ["track.wav"])
                settings.volume = 1.0
                self.assertEqual(list((await anext(frames)).data), [1200])
                self.assertEqual(decodes, ["track.wav", "track.wav"])
            finally:
                await frames.aclose()

    async def test_empty_decoder_fails_without_looping(self):
        async def decode(_path):
            for frame in ():
                yield frame

        with patch("agent.audio_frames_from_file", decode):
            frames = _music_frames("invalid.mp3", PlaybackSettings(1.0, None))
            with self.assertRaisesRegex(ValueError, "no decodable audio"):
                await anext(frames)


class CachedTrackTests(unittest.TestCase):
    def test_resume_and_repeat_play_reuse_existing_valid_audio_file(self):
        fd, path = tempfile.mkstemp(suffix=".mp3")
        os.close(fd)
        try:
            url = "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/test/song.mp3"
            self.assertTrue(_can_reuse_audio_file(url, url, path))
            self.assertFalse(_can_reuse_audio_file(url + "?another", url, path))
            self.assertFalse(_can_reuse_audio_file(url, url, path + ".missing"))
            self.assertFalse(_can_reuse_audio_file(url, url, None))
        finally:
            os.unlink(path)


class DecodePacketTests(unittest.TestCase):
    def test_decodes_livekit_data_received_bytes(self):
        packet = {
            "type": "ecocast.background_audio",
            "action": "pause",
            "volume": 0.25,
        }
        self.assertEqual(_decode_packet(json.dumps(packet).encode()), packet)

    def test_decodes_string_payload(self):
        packet = {"type": "ecocast.background_audio", "action": "play"}
        self.assertEqual(_decode_packet(json.dumps(packet)), packet)

    def test_rejects_non_json_and_non_object_payloads(self):
        self.assertIsNone(_decode_packet(b"not json"))
        self.assertIsNone(_decode_packet(b'["not", "an object"]'))
        self.assertIsNone(_decode_packet(None))

    def test_accepts_valid_signed_control_packet(self):
        command = {
            "type": "ecocast.background_audio",
            "action": "pause",
            "url": None,
            "volume": 0.35,
            "requested_by": "host-user-id",
            "room_name": "live-room-uuid",
            "issued_at": int(time.time()),
            "command_id": "test-command-1",
        }
        payload = json.dumps(command, separators=(",", ":"))
        signature = hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest()
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": payload,
            "signature": signature,
        }
        self.assertEqual(
            _decode_signed_command(json.dumps(envelope).encode(), "test-secret"),
            command,
        )

    def test_rejects_forged_or_wrongly_signed_control_packet(self):
        command = {"type": "ecocast.background_audio", "action": "pause"}
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": json.dumps(command),
            "signature": "not-a-valid-signature",
        }
        self.assertIsNone(_decode_signed_command(json.dumps(envelope).encode(), "test-secret"))

    def test_rejects_audio_urls_outside_public_supabase_audio_bucket(self):
        self.assertTrue(
            _is_allowed_audio_url(
                "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/user/bg-music/song.mp3"
            )
        )
        self.assertFalse(_is_allowed_audio_url("https://example.com/song.mp3"))
        self.assertFalse(
            _is_allowed_audio_url(
                "https://rxhtbajuimtfnjbqhfji.supabase.co:8443/storage/v1/object/public/audio/song.mp3"
            )
        )
        self.assertFalse(
            _is_allowed_audio_url(
                "https://user@rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/song.mp3"
            )
        )
        self.assertFalse(
            _is_allowed_audio_url(
                "https://attacker.supabase.co/storage/v1/object/public/audio/song.mp3"
            )
        )
        self.assertFalse(
            _is_allowed_audio_url(
                "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/covers/image.png"
            )
        )
        self.assertFalse(
            _is_allowed_audio_url(
                "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/../private.mp3"
            )
        )

    def test_accepts_valid_signed_volume_command(self):
        command = {
            "type": "ecocast.background_audio",
            "action": "volume",
            "url": "https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/test/song.mp3",
            "volume": 0.2,
            "requested_by": "host-user-id",
            "room_name": "live-room-uuid",
            "issued_at": int(time.time()),
            "command_id": "volume-command-1",
        }
        payload = json.dumps(command, separators=(",", ":"))
        signature = hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest()
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": payload,
            "signature": signature,
        }
        self.assertEqual(
            _decode_signed_command(json.dumps(envelope).encode(), "test-secret"),
            command,
        )

    def test_rejects_unsupported_signed_audio_action(self):
        command = {
            "type": "ecocast.background_audio",
            "action": "delete-room",
            "room_name": "live-room-uuid",
            "issued_at": int(time.time()),
            "command_id": "invalid-command",
        }
        payload = json.dumps(command, separators=(",", ":"))
        signature = hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest()
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": payload,
            "signature": signature,
        }
        self.assertIsNone(_decode_signed_command(json.dumps(envelope).encode(), "test-secret"))

    def test_rejects_invalid_volume_command(self):
        command = {
            "type": "ecocast.background_audio",
            "action": "volume",
            "volume": 1.5,
            "requested_by": "host-user-id",
            "room_name": "live-room-uuid",
            "issued_at": int(time.time()),
            "command_id": "invalid-volume",
        }
        payload = json.dumps(command, separators=(",", ":"))
        signature = hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest()
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": payload,
            "signature": signature,
        }
        self.assertIsNone(_decode_signed_command(json.dumps(envelope).encode(), "test-secret"))

    def test_rejects_stale_signed_control_packet(self):
        command = {
            "type": "ecocast.background_audio",
            "action": "pause",
            "room_name": "live-room-uuid",
            "issued_at": int(time.time()) - 120,
            "command_id": "stale-command",
        }
        payload = json.dumps(command, separators=(",", ":"))
        signature = hmac.new(b"test-secret", payload.encode(), hashlib.sha256).hexdigest()
        envelope = {
            "type": "ecocast.background_audio_command",
            "payload": payload,
            "signature": signature,
        }
        self.assertIsNone(_decode_signed_command(json.dumps(envelope).encode(), "test-secret"))


if __name__ == "__main__":
    unittest.main()


class TrackPartTests(unittest.TestCase):
    def test_segment_boundaries(self):
        from agent import _parts, PART_BYTES, MAX_TRACK_BYTES
        base = ('https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/'
                '12345678-1234-1234-1234-123456789abc/bg-music/456/'
                '12345678-1234-1234-1234-123456789abc_')
        for size in (1, PART_BYTES, PART_BYTES+1, 78*1024*1024, MAX_TRACK_BYTES):
            parts = list(_parts(f'{base}{size}_0.mp3'))
            self.assertEqual(sum(n for _, n in parts), size)
            self.assertLessEqual(len(parts), 100)
            self.assertEqual(parts[-1][0], f'{base}{size}_{len(parts)-1}.mp3')
        with self.assertRaises(ValueError):
            list(_parts(f'{base}{MAX_TRACK_BYTES+1}_0.mp3'))

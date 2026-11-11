import asyncio
import hashlib
import hmac
import inspect
import json
import unittest
import time
import os
import tempfile

from agent import _announce_audio_publisher, _can_reuse_audio_file, _decode_packet, _decode_signed_command, _is_allowed_audio_url, _publisher_metadata, _wrap_async_data_handler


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


class PublisherStartupTests(unittest.IsolatedAsyncioTestCase):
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

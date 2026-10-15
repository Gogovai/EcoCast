import hashlib
import hmac
import json
import unittest
import time

from agent import _decode_packet, _decode_signed_command, _is_allowed_audio_url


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

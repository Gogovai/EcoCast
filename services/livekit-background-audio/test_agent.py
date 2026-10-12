import json
import unittest

from agent import _decode_packet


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


if __name__ == "__main__":
    unittest.main()

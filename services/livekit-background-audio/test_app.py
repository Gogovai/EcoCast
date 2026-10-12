import struct
import unittest

from fastapi import HTTPException

from app import _scale_pcm, _validate_media_url


class BackgroundAudioValidationTests(unittest.TestCase):
    def test_accepts_https_media_url(self):
        self.assertEqual(
            _validate_media_url("https://cdn.example.com/music.mp3"),
            "https://cdn.example.com/music.mp3",
        )

    def test_rejects_non_https_media_url(self):
        with self.assertRaises(HTTPException):
            _validate_media_url("http://cdn.example.com/music.mp3")

    def test_rejects_loopback_media_url(self):
        with self.assertRaises(HTTPException):
            _validate_media_url("https://127.0.0.1/music.mp3")

    def test_scales_signed_16_bit_pcm(self):
        source = struct.pack("<hhhh", 1000, -1000, 32767, -32768)
        actual = struct.unpack("<hhhh", _scale_pcm(source, 0.5))
        self.assertEqual(actual, (500, -500, 16383, -16384))

    def test_full_volume_preserves_pcm(self):
        source = struct.pack("<hh", 1234, -1234)
        self.assertEqual(_scale_pcm(source, 1.0), bytearray(source))


if __name__ == "__main__":
    unittest.main()

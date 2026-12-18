"""Run with python3 -m unittest discover -s Tests -p test_foliage.py."""
import contextlib
import io
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

import foliage


class FoliageTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.png = self.folder / "shoot.png"
        self.header = b"\x89PNG\r\n\x1a\n" + struct.pack(">I4sII", 13, b"IHDR", 3840, 2160)
        self.png.write_bytes(self.header)

    def check(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return foliage.check(self.folder, "shoot", (0, 0, 10, 10), 60, 8)

    @patch("foliage.subprocess.check_output")
    def test_requires_both_sky_and_leaves_and_less_than_five_percent_dark(self, decode):
        for sky, leaves, dark, expected in [
            (60, 8, 4, True),
            (60, 8, 5, False),
            (59, 8, 4, False),
            (60, 7, 4, False),
            (100, 0, 0, False),
        ]:
            with self.subTest(sky=sky, leaves=leaves, dark=dark):
                neutral = 100 - sky - leaves - dark
                decode.return_value = (bytes([200, 200, 200]) * sky
                                       + bytes([40, 120, 40]) * leaves
                                       + bytes(3 * dark)
                                       + bytes([80, 80, 80]) * neutral)
                self.assertEqual(self.check(), expected)

    @patch("foliage.subprocess.check_output")
    def test_rejects_resized_input_before_decode_and_truncated_rgb_after(self, decode):
        self.png.write_bytes(self.header[:16] + struct.pack(">II", 1920, 1080))
        with self.assertRaisesRegex(ValueError, "3840 x 2160"):
            self.check()
        decode.assert_not_called()
        self.png.write_bytes(self.header)
        decode.return_value = bytes(299)
        with self.assertRaisesRegex(ValueError, "incomplete crop"):
            self.check()

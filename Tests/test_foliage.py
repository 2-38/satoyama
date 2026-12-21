"""Run with python3 -m unittest discover -s Tests -p test_foliage.py."""
import contextlib
import io
import math
from pathlib import Path
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch

_TESTS_DIR = str(Path(__file__).resolve().parent)
if _TESTS_DIR not in sys.path:
    sys.path.insert(0, _TESTS_DIR)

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

    @patch("foliage.subprocess.check_output")
    def test_rejects_corrupted_ihdr_length_before_decode(self, decode):
        for bad_len in (0, 12, 14, 99):
            with self.subTest(ihdr_len=bad_len):
                self.png.write_bytes(
                    b"\x89PNG\r\n\x1a\n" + struct.pack(">I4sII", bad_len, b"IHDR", 3840, 2160)
                )
                with self.assertRaisesRegex(ValueError, "3840 x 2160"):
                    self.check()
        decode.assert_not_called()

    @patch("foliage.subprocess.check_output")
    def test_rejects_invalid_crop_boxes_and_thresholds_before_decode(self, decode):
        bad_boxes = [
            (10, 10, 10, 20),          # zero width (would divide by zero)
            (10, 10, 20, 10),          # zero height
            (20, 0, 10, 10),           # inverted x
            (0, 20, 10, 10),           # inverted y
            (-1, 0, 10, 10),           # negative x
            (0, -1, 10, 10),           # negative y
            (3830, 0, 3841, 10),       # right past 3840
            (0, 2150, 10, 2161),       # bottom past 2160
            (False, 0, 10, 10),        # bool coordinate
            (0.0, 0, 10, 10),          # float coordinate
            (0, 0, 10),                # wrong arity
        ]
        for box in bad_boxes:
            with self.subTest(box=box):
                with self.assertRaisesRegex(ValueError, "crop box"):
                    foliage.check(self.folder, "shoot", box, 60, 8)
        for bad_sky, bad_green in [
            (-1, 8),
            (101, 8),
            (60, -0.1),
            (60, 100.1),
            (math.nan, 8),
            (60, math.inf),
            (10**309, 8),
            (60, -(10**309)),
            (True, 8),
            (60, False),
        ]:
            with self.subTest(min_sky=bad_sky, min_green=bad_green):
                with self.assertRaisesRegex(ValueError, "thresholds"):
                    foliage.check(self.folder, "shoot", (0, 0, 10, 10), bad_sky, bad_green)
        decode.assert_not_called()

    @patch("foliage.subprocess.check_output")
    def test_accepts_full_frame_edge_crop_box(self, decode):
        decode.return_value = bytes([200, 200, 200]) * 80 + bytes([40, 120, 40]) * 20
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertTrue(foliage.check(self.folder, "shoot", (3830, 2150, 3840, 2160), 60, 8))
        decode.assert_called_once()

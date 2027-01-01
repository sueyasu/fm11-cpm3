#!/usr/bin/env python3
"""Round-trip and malformed-image checks for raw2d88."""
from pathlib import Path
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import raw2d88


class ConversionTest(unittest.TestCase):
    def test_round_trip(self):
        for media, fmt in raw2d88.FORMATS.items():
            with self.subTest(media=media):
                raw = (bytes(range(251)) * ((fmt.RAW_SIZE + 250) // 251))[:fmt.RAW_SIZE]
                d88 = raw2d88.raw_to_d88(raw)
                self.assertEqual(raw2d88.d88_to_raw(d88), raw)
                # Reverse sector storage order on first track; RAW is CHR ordered.
                first, second = struct.unpack_from("<II", d88, 0x20)
                record_size = 16 + (1024 if media == "2hd" else 256)
                sectors = [d88[i:i+record_size] for i in range(first, second, record_size)]
                reordered = d88[:first] + b"".join(reversed(sectors)) + d88[second:]
                self.assertEqual(raw2d88.d88_to_raw(reordered), raw)
                with self.assertRaises(ValueError):
                    raw2d88.d88_to_raw(d88[:-1])
                bad = bytearray(d88)
                bad[first + 2] = 0
                with self.assertRaises(ValueError):
                    raw2d88.d88_to_raw(bad)
                bad = bytearray(d88)
                bad[first + 8] = 0xb0
                with self.assertRaises(ValueError):
                    raw2d88.d88_to_raw(bad)

    def test_wrong_raw_size(self):
        with self.assertRaises(ValueError):
            raw2d88.raw_to_d88(bytes(123))


if __name__ == "__main__":
    unittest.main()

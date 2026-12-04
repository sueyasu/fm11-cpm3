#!/usr/bin/env python3
"""Check FM-11 RAM requirement metadata without CP/M host tools."""
import struct
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from mk_cpm3_loader import stamp_ram_requirement, required_banks

class RamRequirementTest(unittest.TestCase):
    def test_banked(self):
        header = struct.pack("<BBBBH", 0xfb, 14, 0xc0, 54, 0xf300)
        system = header.ljust(256 + (14+54)*256, b"\0")
        for kib in range(128, 1025, 128):
            stamped = stamp_ram_requirement(system, kib, True)
            self.assertEqual(required_banks(stamped), kib//64)
            self.assertEqual(stamped[:6], system[:6])
            self.assertEqual(stamped[11:], system[11:])
        with self.assertRaises(ValueError):
            required_banks(system)
        with self.assertRaises(ValueError):
            stamp_ram_requirement(system, 192, True)
    def test_nonbanked(self):
        system = struct.pack("<BBBBH", 0xfb, 30, 0, 0, 0xf300).ljust(256+30*256,b"\0")
        self.assertEqual(stamp_ram_requirement(system, 128, False), system)
        self.assertEqual(required_banks(system), 2)

if __name__ == "__main__":
    unittest.main()

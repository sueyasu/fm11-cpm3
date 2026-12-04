#!/usr/bin/env python3
"""Host checks for the current runtime allocation and image load limits.

The RAM disk checks model geometry; they do not execute Z80 BIOS code.
"""
import struct
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from mk_cpm3_loader import validate_system, stamp_ram_requirement, required_banks

class RuntimeLayout(unittest.TestCase):
    def test_ramdisk_geometry(self):
        for banks in range(4, 17, 2):
            blocks = 11 + (banks - 3)*16
            self.assertLess(blocks, 256)
            self.assertEqual(blocks*2, 54 + (banks-4)*32)
            used = set()
            for track in range(blocks):
                bank, addr = ((2, 0x6800 + track*2048) if track < 11
                              else (3+(track-11)//16, 0x4000+((track-11)%16)*2048))
                for sector in range(16):
                    start = addr + sector*128
                    self.assertTrue(2 <= bank < banks)
                    self.assertTrue(0x4000 <= start <= 0xbf80)
                    if bank == 2:
                        self.assertGreaterEqual(start, 0x6800)
                    self.assertNotIn((bank,start), used)
                    used.add((bank,start))
            self.assertEqual(len(used), blocks*16)
            self.assertEqual(max(used), (banks-1,0xbf80))

    def test_load_bounds(self):
        def image(top, pages, btop, bpages, entry):
            return struct.pack("<BBBBH",top,pages,btop,bpages,entry).ljust(
                256+256*(pages+bpages), bytes(1))
        good = image(0xfb,15,0xc0,55,0xf300)
        self.assertEqual(required_banks(stamp_ram_requirement(good,128,True)),2)
        for bad in (image(0xfc,15,0xc0,55,0xf300),
                    image(0xfb,60,0xc0,55,0xf300),
                    image(0xfb,15,0xc0,129,0xf300),
                    image(0xfb,15,0xc0,55,0x100),
                    good[:-1]):
            with self.assertRaises(ValueError):
                validate_system(bad,True)

if __name__ == "__main__":
    unittest.main()

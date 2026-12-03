#!/usr/bin/env python3
"""Regression checks for CP/M text staging and assembler diagnostics."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("prepare_cpm3", Path(__file__).resolve().parents[1] / "tools" / "prepare_cpm3.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class CpmTextTest(unittest.TestCase):
    def test_line_endings(self):
        original = b"A\nB\r\nC\rD\n\x1a"
        self.assertEqual(module.cpm_text(original), b"A\r\nB\r\nC\r\nD\r\n\x1a")
        self.assertEqual(module.cpm_text(module.cpm_text(original)), module.cpm_text(original))

    def test_diagnostics(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "rmac.log"
            log.write_bytes(b"CP/M RMAC ASSEM 1.1\r\n000H USE FACTOR\r\nEND OF ASSEMBLY\r\n")
            module.check_assembly_log(log)
            for diagnostic in (b"S0000 220000", b"E0012 000005CA", b"U               if BANKED", b"3 ERRORS"):
                log.write_bytes(diagnostic + b"\r\nEND OF ASSEMBLY\r\n")
                with self.assertRaises(ValueError):
                    module.check_assembly_log(log)

    def test_expected_phase_diagnostics(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "loader3.rel.log"
            expected = module.ccp_expected_addresses()
            lines = [f"P{expected[f'equ{i}']:04X} =         equ{i} equ label" for i in range(1, 11)]
            log.write_text("\n".join(lines))
            module.check_assembly_log(log)
            log.write_text("\n".join(lines + ["P0100 = other equ label"]))
            with self.assertRaises(ValueError):
                module.check_assembly_log(log)
            log.write_text("\n".join(["P0101 = equ1 equ label"] + lines[1:]))
            with self.assertRaises(ValueError):
                module.check_assembly_log(log)
            log.write_text("\n".join(lines[1:]))
            with self.assertRaises(ValueError):
                module.check_assembly_log(log)
            log = Path(tmp) / "ccp3.hex.log"
            log.write_text("P0D80 = equ12 equ ccpend\n")
            module.check_assembly_log(log)
            log.write_text("P0D81 = equ12 equ ccpend\n")
            with self.assertRaises(ValueError):
                module.check_assembly_log(log)
            log = Path(tmp) / "other.rel.log"
            log.write_text("P0100 = equ1 equ label\n")
            with self.assertRaises(ValueError):
                module.check_assembly_log(log)


if __name__ == "__main__":
    unittest.main()

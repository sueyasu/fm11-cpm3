#!/usr/bin/env python3
"""Stage 1-B boot media, preserving the existing 2D filesystem geometry."""
import argparse
from pathlib import Path
import struct
from mk2d_d88 import make_raw, make_d88, CPM_SYSTEM_SIZE

def diagnostic_system():
    # CPMLDR reads header, display record, then pages in descending
    # 128-byte records. Test one page at E000, with a marker in E080.
    header = struct.pack("<BBBBH", 0xE1, 1, 0, 0, 0xE000).ljust(128, b"\0")
    display = b"\r\nFM-11 CPMLDR test image\r\n$".ljust(128, b"\0")
    high = b"\xA5" + bytes(127)
    # LD SP,E000; LD A,(E080); CP A5; JR NZ,halt; print via mailbox.
    code = bytearray.fromhex("3100e03a80e0fea5")
    code += b"\x20\x00"  # JR NZ, halt
    code += b"\x21\x00\x00" # LD HL,message
    loop = len(code)
    code += bytes.fromhex("7eb7280032f9fb3e1232f6fbaf3205fd0023")
    code += bytes([0x18, (loop - len(code) - 2) & 255])
    halt = len(code)
    code += bytes.fromhex("f37618fc")
    message = len(code)
    code[9] = (halt - 10) & 255
    code[11:13] = struct.pack("<H", 0xE000 + message)
    code[loop+3] = (halt - (loop+4)) & 255
    code += b"\r\nCPMLDR LOAD OK\r\n\0"
    assert len(code) <= 128
    return header + display + high + code.ljust(128, b"\0")

def main():
    p = argparse.ArgumentParser()
    for name in ("ipl", "ioserver", "loader", "output"):
        p.add_argument("--"+name, type=Path, required=True)
    p.add_argument("--system", type=Path)
    p.add_argument("--missing-system", action="store_true")
    args = p.parse_args()
    loader = args.loader.read_bytes()
    if not 0 < len(loader) <= CPM_SYSTEM_SIZE or loader[0] != 0x31:
        p.error("invalid CPMLDR COM or loader exceeds cylinder-1 payload")
    args.output.mkdir(parents=True, exist_ok=True)
    files = []
    if not args.missing_system:
        sysfile = args.output / "CPM3.SYS"
        sysfile.write_bytes(args.system.read_bytes() if args.system else diagnostic_system())
        files.append(sysfile)
    raw = make_raw(args.ipl.read_bytes(), loader.ljust(CPM_SYSTEM_SIZE,b"\0"), args.ioserver.read_bytes(), files)
    (args.output / "fm11_cpm3_loader_2d.raw").write_bytes(raw)
    (args.output / "fm11_cpm3_loader_2d.d88").write_bytes(make_d88(raw,"FM11 CPM3 LDR"))
    print(f"CPMLDR: {len(loader)} bytes at 0100h; image: {args.output}")

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Stage 1-B boot media, preserving the existing 2D filesystem geometry."""
import argparse
from pathlib import Path
import struct
import tempfile
import mk2d_d88
import mk2hd_d88
import mk_hdd_boot
from mk_hdd_data import MODELS

CPM_SYSTEM_SIZE = mk2d_d88.CPM_SYSTEM_SIZE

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

RAM_MAGIC = b"FM11"

def stamp_ram_requirement(system, ram_kib, banked):
    validate_system(system, banked)
    if ram_kib not in range(128, 1025, 128):
        raise ValueError("RAM must be 128..1024 KiB in 128 KiB steps")
    if banked:
        system = bytearray(system)
        system[6:11] = RAM_MAGIC + bytes([ram_kib // 64])
        return bytes(system)
    return system


def required_banks(system):
    if len(system) < 128:
        raise ValueError("truncated CPM3.SYS header")
    if not system[3]:
        return 2
    if system[6:10] != RAM_MAGIC or system[10] not in range(2, 17, 2):
        raise ValueError("missing or invalid FM-11 RAM requirement; regenerate CPM3.SYS")
    return system[10]


def validate_system(system, banked=False):
    if len(system) < 256:
        raise ValueError("truncated CPM3.SYS")
    top, pages, btop, bpages, entry = struct.unpack_from("<BBBBH", system)
    low = top - pages
    layout = (f"resident={low*256:04X}-{top*256:04X} (exclusive), "
              f"banked={(btop-bpages)*256:04X}-{btop*256:04X} (exclusive), "
              f"entry={entry:04X}, pages={pages}/{bpages}")
    if not pages or top > 0xfb or low < (0xc0 if banked else 0x1b):
        raise ValueError("unsafe resident CPM3.SYS load range: " + layout)
    if banked:
        if not bpages or btop > 0xc0 or btop-bpages < 0x40:
            raise ValueError("unsafe banked CPM3.SYS load range: " + layout)
        if not (low*256 <= entry < top*256 or
                (btop-bpages)*256 <= entry < btop*256):
            raise ValueError("entry outside loaded system: " + layout)
    elif bpages or not low*256 <= entry < top*256:
        raise ValueError("unsafe nonbanked CPM3.SYS load map")
    if len(system) < 256 + (pages+bpages)*256:
        raise ValueError("truncated CPM3.SYS payload")


def main():
    p = argparse.ArgumentParser()
    for name in ("ipl", "ioserver", "loader", "output"):
        p.add_argument("--"+name, type=Path, required=True)
    p.add_argument("--cpu", choices=("6809", "8088"), default="6809")
    p.add_argument("--media", choices=("2d", "2hd", "hdd"), default="2d")
    p.add_argument("--model", choices=MODELS, default="m2233b")
    p.add_argument("--system", type=Path)
    p.add_argument("--ccp", type=Path)
    p.add_argument("--commands", type=Path)
    p.add_argument("--extra-command", type=Path, action="append", default=[])
    p.add_argument("--runtime", action="store_true")
    p.add_argument("--banked", action="store_true")
    p.add_argument("--missing-system", action="store_true")
    args = p.parse_args()
    loader = args.loader.read_bytes()
    if not 0 < len(loader) <= CPM_SYSTEM_SIZE or loader[0] != 0x31:
        p.error("invalid CPMLDR COM or loader exceeds cylinder-1 payload")
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="fm11-cpm3-") as tmp:
        build_image(args, p, loader, Path(tmp))


def build_image(args, p, loader, staging):
    files = []
    if not args.missing_system:
        sysfile = staging / "CPM3.SYS"
        sysfile.write_bytes(args.system.read_bytes() if args.system else diagnostic_system())
        files.append(sysfile)
    if args.runtime:
        if not args.system or not args.ccp or args.missing_system:
            p.error("runtime requires --system and --ccp")
        system = args.system.read_bytes()
        if len(system) < 256:
            p.error("truncated CPM3.SYS")
        top, pages, btop, bpages, entry = struct.unpack_from("<BBBBH", system)
        try:
            validate_system(system, args.banked)
            required_banks(system)
        except ValueError as exc:
            p.error(str(exc))
        ccp = staging / "CCP.COM"
        ccp.write_bytes(args.ccp.read_bytes())
        if ccp.stat().st_size != 3200:
            p.error("unexpected CCP.COM size")
        files.append(ccp)
        if args.commands:
            files.extend(p for p in sorted(args.commands.iterdir()) if p.suffix.lower() in (".com", ".hlp") and p.name.lower() not in ("ccp.com","rmac.com","mac.com","link.com","gencpm.com"))
        files.extend(args.extra_command)
    if args.media == "hdd":
        stem = "fm11_cpm3_" + ("" if args.runtime else "loader_")
        if args.cpu == "8088":
            stem += "8088_"
        path = args.output / (stem + args.model + ".img")
        raw = mk_hdd_boot.build_image(
            args.model, args.ipl.read_bytes(), args.ioserver.read_bytes(),
            loader.ljust(CPM_SYSTEM_SIZE, b"\0"), files, cpu=args.cpu, cpm3=True)
        with path.open("xb") as f:
            f.write(raw)
        print(f"{path}: {len(raw)} bytes; boot drive I:")
        return
    media = mk2d_d88 if args.media == "2d" else mk2hd_d88
    raw = media.make_raw(args.ipl.read_bytes(), loader.ljust(CPM_SYSTEM_SIZE,b"\0"), args.ioserver.read_bytes(), files)
    stem = ("fm11_cpm3_" if args.runtime else "fm11_cpm3_loader_") + args.media
    if args.cpu == "8088":
        stem = stem.replace("cpm3_", "cpm3_8088_", 1)
    (args.output / (stem+".raw")).write_bytes(raw)
    label = ("FM11 CPM3 " if args.runtime else "FM11 LDR ") + args.media.upper()
    (args.output / (stem+".d88")).write_bytes(media.make_d88(raw,label))
    print(f"CPMLDR: {len(loader)} bytes at 0100h; image: {args.output}")

if __name__ == "__main__":
    main()

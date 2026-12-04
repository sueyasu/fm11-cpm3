#!/usr/bin/env python3
"""Stage the nonbanked BIOS without modifying the pinned DRI sources."""
from pathlib import Path
import shutil
import re
import argparse
from prepare_cpm3 import ROOT, BASE, BUILD, cpm_text

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--media", choices=("2d", "2hd", "hdd"), default="2d")
    parser.add_argument("--banked", action="store_true")
    parser.add_argument("--ram-kib", type=int, default=128, choices=range(128, 1025, 128))
    parser.add_argument("--loader", type=Path)
    args = parser.parse_args()
    if args.loader is not None:
        src = (BASE / "upstream" / "cpmldr.asm").read_text()
        old = "\tlda\tbank$len\n\tora\ta\n\tjz\texecute\n"
        if src.count(old) != 1:
            raise ValueError("unexpected CPMLDR bank load sequence")
        src = src.replace(old, old + "\tcall\tbios$pg+81\t; select OS bank for banked payload\n\tlda\tbank$len\n")
        header = "\tcall\tread$proc\t;read the load record\n"
        if src.count(header) != 1:
            raise ValueError("unexpected CPMLDR header read sequence")
        src = src.replace(header, header + "\tcall\tbios$pg+90\t; validate required RAM\n")
        (args.loader / "cpmldr.asm").write_bytes(cpm_text(src.encode("ascii")))
        return
    dst = BUILD / ("system" if args.media == "2d" else "system-" + args.media)
    if args.banked:
        dst = dst.with_name(dst.name + "-banked")
    dst.mkdir(parents=True, exist_ok=True)
    src = (BASE / "upstream" / "bioskrnl.asm").read_text()
    replacements = [
        (r"^banked[ \t]+equ[ \t]+true[ \t]*$", "banked equ true" if args.banked else "banked equ false"),
        (r"^[ \t]*maclib[ \t]+modebaud[^\n]*$", "mb$xonxoff equ 10h"),
        (r"^flush:[ \t]*\n[ \t]*xra[ \t]+a[ \t]*![ \t]*ret[^\n]*$", "flush:\n\tjmp ?fmsync"),
        (r"^[ \t]*extrn[ \t]+\?time[ \t]*;[ \t]*signal time operation[ \t]*$", "\textrn ?time,?fmsync"),
        (r"^in\$scan:[ \t]*\n[ \t]*push[ \t]+h[^\n]*$", "in$scan:\n\tmov a,l ! ora a ! jnz in$multi\n\tmov a,h ! cpi 80h ! jz in$crt\n\tcpi 40h ! jz in$tty\n\tjmp in$multi\nin$crt: mvi b,0 ! jmp ?ci\nin$tty: mvi b,1 ! jmp ?ci\nin$multi:\n\tpush h"),
    ]
    for pattern, new in replacements:
        src, count = re.subn(pattern, lambda match: new, src, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"unexpected upstream BIOS match count {count}: {pattern}")
    (dst / "bioskrnl.asm").write_bytes(cpm_text(src.encode("ascii")))
    for name, origin in (("scb.asm", BASE/"upstream"), ("fm11bios.asm", BASE/"fm11"), ("gencpm.dat", BASE/"fm11")):
        (dst/name).write_bytes(cpm_text((origin/name).read_bytes()))
    config = (BASE / "fm11" / "gencpm.dat").read_text()
    config = config.replace("BOOTDRV = A", "BOOTDRV = " + {"2d": "A", "2hd": "E", "hdd": "I"}[args.media])
    if args.banked:
        bios = (BASE / "fm11" / "fm11bios.asm").read_text().replace("bankmode equ 0", "bankmode equ 1").replace("CP/M 3 - nonbanked", "CP/M 3 - banked")
        # Only the universal 128 KiB layout leaves all extra banks free.
        # Explicit larger GENCPM profiles remain available for diagnostics.
        if args.ram_kib == 128:
            bios = bios.replace("dynhash equ 0", "dynhash equ 1")
        (dst / "fm11bios.asm").write_bytes(cpm_text(bios.encode("ascii")))
        config = config.replace("BNKSWT = N", "BNKSWT = Y")
        # Bank 0 directory buffers cannot be allocated in other banks.
        # Reserve 4000-7FFF; the observed system starts at 8B00.
        # Leave 8000-8AFF as headroom for growth and validate the load map.
        segments = [(0x40, 0x40, 0)] + [(0x40, 0x80, bank) for bank in range(2, args.ram_kib // 64)]
        config += f"COMBAS = C0\nNUMSEGS = {len(segments):02X}\n"
        for i, (start, size, bank) in enumerate(segments):
            config += f"MEMSEG{i:02d} = {start:02X},{size:02X},{bank:02X}\n"
        config = re.sub(r"^(?:ODIRDRV|ODTADRV|OVLYDIR|OVLYDTA)[A-I] = .*\n", "", config, flags=re.M)
        config = re.sub(r"^(NDIRREC|NDTAREC)([A-I]) = .*", r"\1\2 = 01", config, flags=re.M)
        config += "".join(f"ALTBNKS{d} = {'Y' if args.ram_kib > 128 else 'N'}\n" for d in "ABCDEFGHI")
    (dst / "gencpm.dat").write_bytes(cpm_text(config.encode("ascii")))
    for name in ("rmac.com", "link.com", "gencpm.com"):
        shutil.copyfile(BASE/"dist"/name, dst/name)
    modules = ("bnkbdos3.spr", "resbdos3.spr") if args.banked else ("bdos3.spr",)
    for name in (*modules, "ccp.com"):
        shutil.copyfile(BUILD/"core"/name, dst/name)

if __name__ == "__main__":
    main()

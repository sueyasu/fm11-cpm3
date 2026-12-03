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
    args = parser.parse_args()
    dst = BUILD / ("system" if args.media == "2d" else "system-" + args.media)
    dst.mkdir(parents=True, exist_ok=True)
    src = (BASE / "upstream" / "bioskrnl.asm").read_text()
    replacements = [
        (r"^banked[ \t]+equ[ \t]+true[ \t]*$", "banked equ false"),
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
    if args.media != "2d":
        config = (BASE / "fm11" / "gencpm.dat").read_text()
        config = config.replace("BOOTDRV = A", "BOOTDRV = " + {"2hd": "E", "hdd": "I"}[args.media])
        (dst / "gencpm.dat").write_bytes(cpm_text(config.encode("ascii")))
    for name in ("rmac.com", "link.com", "gencpm.com"):
        shutil.copyfile(BASE/"dist"/name, dst/name)
    for name in ("bdos3.spr", "ccp.com"):
        shutil.copyfile(BUILD/"core"/name, dst/name)

if __name__ == "__main__":
    main()

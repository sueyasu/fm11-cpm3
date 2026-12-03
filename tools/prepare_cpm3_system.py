#!/usr/bin/env python3
"""Stage the nonbanked BIOS without modifying the pinned DRI sources."""
from pathlib import Path
import shutil
from prepare_cpm3 import ROOT, BASE, BUILD, cpm_text

def main():
    dst = BUILD / "system"
    dst.mkdir(parents=True, exist_ok=True)
    src = (BASE / "upstream" / "bioskrnl.asm").read_text()
    replacements = {
        "banked\tequ true": "banked\tequ false",
        "\tmaclib modebaud\t\t; define mode bits": "mb$xonxoff equ 10h",
        "flush:\n\txra a ! ret\t\t; return with no error": "flush:\n\tjmp ?flushio",
        "\textrn ?time\t\t; signal time operation": "\textrn ?time,?flushio",
        "in$scan:\n\tpush h": "in$scan:\n\tmov a,l ! ora a ! jnz in$multi\n\tmov a,h ! cpi 80h ! jz in$crt\n\tcpi 40h ! jz in$tty\n\tjmp in$multi\nin$crt: mvi b,0 ! jmp ?ci\nin$tty: mvi b,1 ! jmp ?ci\nin$multi:\n\tpush h",
    }
    for old, new in replacements.items():
        if src.count(old) != 1:
            raise ValueError("unexpected upstream BIOS text: " + old)
        src = src.replace(old, new)
    (dst / "bioskrnl.asm").write_bytes(cpm_text(src.encode("ascii")))
    for name, origin in (("scb.asm", BASE/"upstream"), ("fm11bios.asm", BASE/"fm11"), ("gencpm.dat", BASE/"fm11")):
        (dst/name).write_bytes(cpm_text((origin/name).read_bytes()))
    for name in ("rmac.com", "link.com", "gencpm.com"):
        shutil.copyfile(BASE/"dist"/name, dst/name)
    for name in ("bdos3.spr", "ccp.com"):
        shutil.copyfile(BUILD/"core"/name, dst/name)

if __name__ == "__main__":
    main()

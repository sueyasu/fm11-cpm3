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
    # Use only the first reserved BIOS vector; leave other entries intact.
    reserved = "\tjmp 0\t\t; reserved for future expansion"
    if src.count(reserved) != 3:
        raise ValueError("unexpected BIOS reserved vectors")
    src = src.replace(reserved, "\tjmp ?meminfo\t; FM-11 memory query", 1)
    src = src.replace(reserved, "\tjmp ?rawapi\t; FM-11 raw disk API", 1)
    src = src.replace("\textrn ?bank\t", "\textrn ?meminfo,?rawapi\n\textrn ?bank\t", 1)
    # Mask unsupported devices before scanning the two-entry CHRTBL.
    # MULTIO is advisory: the BDOS still issues each READ/WRITE.
    replacements = [
        (r"^banked[ \t]+equ[ \t]+true[ \t]*$", "banked equ true" if args.banked else "banked equ false"),
        (r"^[ \t]*maclib[ \t]+modebaud[^\n]*$", "mb$xonxoff equ 10h"),
        (r"^flush:[ \t]*\n[ \t]*xra[ \t]+a[ \t]*![ \t]*ret[^\n]*$", "flush:\n\tjmp ?fmsync"),
        (r"^[ \t]*extrn[ \t]+\?time[ \t]*;[ \t]*signal time operation[ \t]*$", "\textrn ?time,?fmsync"),
        (r"^in\$scan:[ \t]*\n[ \t]*push[ \t]+h[^\n]*$", "in$scan:\n\tmov a,h ! ani 0c0h ! mov h,a ! mvi l,0\n\tmvi a,1ah ! rz\n\tmov a,h ! cpi 80h ! jz in$crt\n\tcpi 40h ! jz in$tty\n\tjmp in$multi\nin$crt: mvi b,0 ! jmp ?ci\nin$tty: mvi b,1 ! jmp ?ci\nin$multi:\n\tpush h"),
    ]
    replacements.extend([
        (r"^multio:[ \t]*\n[ \t]*sta @cnt ! ret[^\n]*$", "multio:\n\tmov a,c ! sta @cnt ! xra a ! ret"),
        (r"^out\$scan:[ \t]*\n", "out$scan:\n\tmov a,h ! ani 0c0h ! mov h,a ! mvi l,0\n\trz\n"),
        (r"^ost\$scan:[ \t]*\n", "ost$scan:\n\tmov a,h ! ani 0c0h ! mov h,a ! mvi l,0\n"),
        (r"^ist\$scan:[ \t]*\n", "ist$scan:\n\tmov a,h ! ani 0c0h ! mov h,a ! mvi l,0\n\trz\n"),
    ])
    for pattern, new in replacements:
        src, count = re.subn(pattern, lambda match: new, src, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"unexpected upstream BIOS match count {count}: {pattern}")
    (dst / "bioskrnl.asm").write_bytes(cpm_text(src.encode("ascii")))
    for name, origin in (("scb.asm", BASE/"upstream"), ("fm11bios.asm", BASE/"fm11"), ("gencpm.dat", BASE/"fm11")):
        (dst/name).write_bytes(cpm_text((origin/name).read_bytes()))
    # SCB offset 13h is the CCP default drive (BDOS scb$pg+AFh).
    scb = (BASE / "upstream" / "scb.asm").read_text()
    scb = scb.replace("\tend", "\tpublic @ccpdrv\n@ccpdrv equ scb$base+13h\n\tend")
    (dst / "scb.asm").write_bytes(cpm_text(scb.encode("ascii")))
    config = (BASE / "fm11" / "gencpm.dat").read_text()
    config = config.replace("BOOTDRV = A", "BOOTDRV = " + {"2d": "A", "2hd": "E", "hdd": "I"}[args.media])
    if args.banked:
        bios = (BASE / "fm11" / "fm11bios.asm").read_text().replace("bankmode equ 0", "bankmode equ 1").replace("CP/M 3 - nonbanked", "CP/M 3 - banked")
        # All extra banks are reserved for runtime allocation.
        bios = bios.replace("dynhash equ 0", "dynhash equ 1")
        (dst / "fm11bios.asm").write_bytes(cpm_text(bios.encode("ascii")))
        config = config.replace("BNKSWT = N", "BNKSWT = Y")
        # Bank 0 directory buffers cannot be allocated in other banks.
        # Reserve 4000-7FFF; the observed system starts at 8B00.
        # Leave 8000-8AFF as headroom for growth and validate the load map.
        config += "COMBAS = C0\nNUMSEGS = 1\nMEMSEG00 = 40,40,00\n"
        config = re.sub(r"^(?:ODIRDRV|ODTADRV|OVLYDIR|OVLYDTA)[A-I] = .*\n", "", config, flags=re.M)
        config = re.sub(r"^(NDIRREC|NDTAREC)([A-I]) = .*", r"\1\2 = 01", config, flags=re.M)
        config += "HASHDRVJ = N\nNDIRRECJ = 01\nNDTARECJ = 01\n"
        config += "".join(f"ALTBNKS{d} = N\n" for d in "ABCDEFGHIJ")
    (dst / "gencpm.dat").write_bytes(cpm_text(config.encode("ascii")))
    for name in ("rmac.com", "link.com", "gencpm.com"):
        shutil.copyfile(BASE/"dist"/name, dst/name)
    modules = ("bnkbdos3.spr", "resbdos3.spr") if args.banked else ("bdos3.spr",)
    for name in (*modules, "ccp.com"):
        shutil.copyfile(BUILD/"core"/name, dst/name)

if __name__ == "__main__":
    main()

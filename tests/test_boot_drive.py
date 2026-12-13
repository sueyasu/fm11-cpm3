#!/usr/bin/env python3
"""Source and mapping regressions for the native boot-drive handoff.

Actual CPU execution and CCP/FORMAT behavior require emulator tests.
"""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
def read(path):
    return (root / path).read_text().lower()

for medium, port in (("2d", "fm11_fdc_drive"), ("2hd", "stdfdc_drive")):
    src = read(f"m6809/ipl_{medium}.asm")
    assert re.search(r"lda\s+>\$fd23\s+coma\s+anda\s+#3\s+" +
                     (r"ora\s+#\$80\s+" if medium == "2d" else "") +
                     r"sta\s+>" + port, src)
    src = read(f"i8086/ipl_{medium}.asm")
    assert "mov dx,0xfd23\n    in al,dx\n    not al\n    and al,3\n    mov [cs:boot_unit],al" in src
    assert "mov dx,fdc_side+1\n    mov al,[cs:boot_unit]" in src
    loaded = src.split("loaded:", 1)[1].split("halt:", 1)[0]
    assert "mov al,[cs:boot_unit]" in loaded
    assert ("or al,4" in loaded) == (medium == "2hd")

native = read("m6809/ioserver.asm")
assert re.search(r"sta\s+boottype.*?lsla\s+lsla\s+sta\s+bootdrv.*?"
                 r"cmpa\s+#8\s+beq\s+bootdriveready\s+lda\s+>\$fd23\s+"
                 r"coma\s+anda\s+#3\s+ora\s+bootdrv\s+sta\s+bootdrv",
                 native, re.S)
assert re.search(r"initbootsystemread\s+lda\s+bootdrv\s+sta\s+mbox_drive", native)
native = read("i8086/ioserver.asm")
assert "mov [boot_drive],al\n    mov [es:bootdrv],al" in native
assert "mov al,[boot_drive]" in native
loader = read("cpm3/fm11/ldrbios.asm")
assert re.search(r"lda bootdrv\s+sta drive", loader)
bios = read("cpm3/fm11/fm11bios.asm")
assert re.search(r"lda bootdrv\s+sta 4\s+sta @ccpdrv", bios)
assert re.search(r"lda bootdrv\s+inr a\s+sta ccpfcb", bios)
fmt = read("command/FORMAT.ASM")
assert re.search(r"loadsource lda 0fbf4h\s+sta iodrv", fmt)
assert re.search(r"parsed\s+lda target\s+lxi h,0fbf4h\s+cmp m\s+jz unsafe", fmt)
for family in range(3):
    for unit in range(4):
        dip = 0xff ^ unit
        decoded = (~dip) & 3
        logical = 8 if family == 2 else family * 4 + decoded
        assert logical == (8 if family == 2 else family * 4 + unit)
        assert logical >> 2 == family
print("PASS: boot unit decoding, native handoff, loader, CCP and FORMAT source")

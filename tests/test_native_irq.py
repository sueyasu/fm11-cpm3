"""Host and optional assembled checks of the single-sector DMA and IRQ input."""
from pathlib import Path
import sys

def read(p):
    return Path(p).read_text()
make = read("Makefile")
assert "MULTI_SECTOR has been removed" in make
assert "-DMULTI_SECTOR" not in make and "test-variants:" not in make
assert "-DCONSOLE_IRQ" not in make
assert "build/compat" not in make
assert "CONSOLE_IRQ" not in read("i8086/local_console.inc")
assert "CONSOLE_IRQ" not in read("i8086/ioserver.asm")
assert "call local_irq_init" in read("i8086/ioserver.asm")
floppy = read("i8086/floppy.inc")
assert "fdc_run" not in floppy and "or al,0x10" not in floppy
assert "mov ax,255" in floppy
for p in ("cpm3/fm11/fm11bios.asm", "cpm3/fm11/ldrbios.asm"):
    assert "sta cpuctl\n        nop\n        nop" in read(p)
handoff = read("i8086/cpu_z80.inc")
assert "mov dx,0xfd2f\n    mov al,1\n    out dx,al" in handoff.split("cpu_service_loop:")[0]
assert "out dx,al\n    times 5 nop" in handoff
wait = read("i8086/local_console.inc").split("local_conin:")[1].split("local_key_valid   db")[0]
assert "\n    hlt" not in wait
assert "sti\n    nop\n    db 0x87,0xdb,0x87,0xd2 ;" in wait
for p in ("m6809/ipl_2d.asm", "m6809/ipl_2hd.asm", "m6809/ioserver.asm"):
    assert "MULTI_SECTOR" not in read(p)
assert "#IOSERVER_DMA_ADDR+IOSERVER_H0_SECTORS*128" in read("m6809/ipl_2hd.asm")
if len(sys.argv) > 1:
    m09, x86 = map(Path, sys.argv[1:3])
    for folder in (m09,x86):
        assert 0 < (folder / "ioserver.bin").stat().st_size <= 0x1800
        for name in ("ipl_2d.bin","ipl_2hd.bin","ipl_hdd.bin"):
            assert 0 < (folder / name).stat().st_size <= 512
    for family, port in (("2d",0x18),("2hd",0x30)):
        blob = (m09 / f"ipl_{family}.bin").read_bytes()
        assert bytes((0x86,0x80,0xb7,0xfd,port)) in blob
        assert bytes((0x86,0x90,0xb7,0xfd,port)) not in blob
    # Both sector paths must select the read/write mask from command bit 5.
    selector = bytes.fromhex("85 20 26 04 86 9c 20 02 86 fc")
    server = (m09 / "ioserver.bin").read_bytes()
    target = server.index(selector)
    # TFR B,A / LBSR (RAW), STA ,Y / LBSR (shared cache/boot).
    for prefix in (bytes.fromhex("1f 98 17"), bytes.fromhex("a7 a4 17")):
        assert any(i + 5 + int.from_bytes(server[i+3:i+5], "big", signed=True) == target
                   for i in range(len(server)-4) if server[i:i+3] == prefix)
    server = (x86 / "ioserver.bin").read_bytes()
    assert bytes.fromhex("ba 2f fd b0 01 ee ba 05 fd b0 01 ee 90 90 90 90 90 e8") in server
    assert bytes.fromhex("fb 90 87 db 87 d2 fa") in server
print("PASS: native single-sector DMA and portable CPU/IRQ hand-off")


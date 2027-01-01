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
assert "mov ax,255" in floppy and "mov ax,1023" in floppy
for p in ("cpm3/fm11/fm11bios.asm", "cpm3/fm11/ldrbios.asm"):
    assert "sta cpuctl\n        nop\n        nop" in read(p)
handoff = read("i8086/cpu_z80.inc")
assert "mov dx,0xfd2f\n    mov al,1\n    out dx,al" in handoff.split("cpu_service_loop:")[0]
assert "out dx,al\n    times 5 nop" in handoff
local = read("i8086/local_console.inc")
server = read("i8086/ioserver.asm")
# READY, HALT and DONE all share a real-time, half-second PTM deadline.
sub = local.split("local_subcall:", 1)[1].split("sub_wait:", 1)[0]
assert sub.count("call sub_wait") == 3 and "mov cx,0xffff" not in sub
assert "jnc .install\n    xor al,al\n    out dx,al" in sub  # release on HALT failure
wait_sub = local.split("sub_wait:", 1)[1].split(".ok:", 1)[0]
assert "call sub_timer_start" in wait_sub and "call disk_timer_pending" in wait_sub
assert "mov ax,0xaf04" in server and "mov ax,0x9f8c" in server
server09 = Path("m6809/ioserver.asm").read_text()
sub09 = server09.split("\nLpcStart\n", 1)[1].split("\nLpcWait\n", 1)[0]
assert sub09.count("lbsr    LpcWait") == 3 and "SUB_WAIT_MAX" not in sub09
assert "bcc     LpcInstall\n        clr     >CPUCTL" in sub09
wait09 = server09.split("\nLpcWait\n", 1)[1].split("\nLpcWaitOk\n", 1)[0]
assert "lbsr    SubTimerStart" in wait09 and "lbsr    DiskTimerPending" in wait09
assert "ldd     #1199" in server09 and "ldd     #35999" in server09

wait = read("i8086/local_console.inc").split("local_conin:")[1].split("local_key_valid   db")[0]
assert "\n    hlt" not in wait
assert "sti\n    nop\n    db 0x87,0xdb,0x87,0xd2 ;" in wait
for p in ("m6809/ipl_2d.asm", "m6809/ipl_2hd.asm", "m6809/ioserver.asm"):
    assert "MULTI_SECTOR" not in read(p)
assert "#IOSERVER_FIRSTSEC" in read("m6809/ipl_2hd.asm")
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


# Only best-effort UC1 output has a deadline. TTY/BAT output is blocking.
mirror09 = server09.split("\nServiceSerialMirror\n", 1)[1].split("\n        lbra    ServiceBad", 1)[0]
assert "lbsr    SubTimerStart" in mirror09 and "lbsr    DiskTimerPending" in mirror09
assert "SER_MIRROR_WAIT" not in server09 and "beq     SerialMirrorWait" in mirror09
mirror86 = server.split("cmp al,0x17", 1)[1].split("jmp failure", 1)[0]
assert "call sub_timer_start" in mirror86 and "call disk_timer_pending" in mirror86
assert "loop .mirror" not in mirror86 and "jz .mirror" in mirror86
assert "beq     ServiceSerialOut" in server09 and "jz .wait_tx" in server
print("PASS: real-time serial mirror deadline; ordinary serial output remains blocking")

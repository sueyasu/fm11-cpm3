"""Check the common loader gates RAM detection on the actual SYS header."""
from pathlib import Path
loader = Path("cpm3/fm11/ldrbios.asm").read_text()
boot = loader.split("boot:   di", 1)[1].split("osbank:", 1)[0]
assert "call probebanks" not in boot
assert "sta ramcount\n        sta 0fbf2h" in boot
check = loader.split("checkram:", 1)[1].split("ramheaderbad:", 1)[0]
assert check.lstrip().startswith("lda 0083h\n        ora a\n        rz")
assert check.index("rz") < check.index("call probebanks") < check.index("call showram")
assert check.index("jnz ramheaderbad") < check.index("call probebanks")
assert loader.count("call probebanks") == 1
mem = Path("command/mem.asm").read_text()
assert 'unknownram: db "Not detected"' in mem
assert "jp z,done             ; no inferred extra-bank allocation" in mem
print("PASS: nonbanked loader skips probing; banked header retains validation")

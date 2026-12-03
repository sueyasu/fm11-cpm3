#!/usr/bin/env python3
"""Verify pinned upstream bytes and stage isolated CP/M 3 work directories."""
import argparse
import hashlib
import json
import re
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "cpm3"
BUILD = ROOT / "build" / "cpm3"
CORE = ("bdos3.spr", "bnkbdos3.spr", "resbdos3.spr", "cpmldr.rel", "ccp.com")
TOOLS = ("rmac.com", "mac.com", "link.com", "gencpm.com")


def verify():
    manifest = json.loads((BASE / "import-manifest.json").read_text())
    listed = set()
    for entry in manifest["files"]:
        p = ROOT / entry["path"]
        data = p.read_bytes()
        digest = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if len(data) != entry["size"] or digest != entry["sha"]:
            raise ValueError(f"upstream byte mismatch: {p}")
        listed.add(p)
    actual = {p for folder in ("dist", "upstream") for p in (BASE / folder).rglob("*") if p.is_file()}
    if listed != actual:
        raise ValueError("upstream manifest does not match directory contents")
    for name in CORE + TOOLS:
        if BASE / "dist" / name not in listed:
            raise ValueError(f"missing required component: {name}")
    print(f"Verified {len(listed)} upstream files ({manifest['revision']})")


def copy_files(src, dst):
    dst.mkdir(parents=True, exist_ok=True)
    for p in src.iterdir():
        if p.is_file():
            shutil.copyfile(p, dst / p.name)


def cpm_text(data):
    """Stage CP/M text with CRLF; preserve other bytes and the imported files."""
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n").replace(b"\n", b"\r\n")


def copy_cpm_text(src, dst):
    dst.write_bytes(cpm_text(src.read_bytes()))


# Forward EQU diagnostics deliberately emitted by the upstream CCP/RSX.
PHASE_SYMBOLS = ("rsxstart", "fixchain", "fixchain1", "fixchain2", "rsx$chain",
                 "reloc", "calcdest", "scbaddr", "banked", "rsxend")


def ccp_expected_addresses():
    source = (BASE / "upstream" / "ccp3.asm").read_text()
    constants = dict((name.lower(), int(value, 16)) for name, value in
                     re.findall(r"(?im)^\s*([\w$]+)\s+equ\s+([0-9a-f]+)h\b", source))
    result = {f"equ{i}": constants[name] for i, name in enumerate(PHASE_SYMBOLS, 1)}
    result["ccporg"] = constants["ccporg"]
    result["equ11"] = constants["ccporg"]
    result["equ12"] = 0x0D80
    return result


def check_assembly_log(path):
    # RMAC/MAC can report errors while returning host status zero.
    # Their diagnostic listing prefixes are a letter followed by an
    # address or whitespace, e.g. S0000, E0012, or U followed by spaces.
    data = path.read_bytes().decode("ascii", errors="replace")
    expected = ccp_expected_addresses() if path.name in ("loader3.rel.log", "ccp3.hex.log") else {}
    allowed = set()
    if path.name == "loader3.rel.log":
        allowed = {f"equ{i}" for i in range(1, 11)} | {"ccporg", "patch"}
    elif path.name == "ccp3.hex.log":
        allowed = {f"equ{i}" for i in range(1, 13)}
    seen = set()
    for line in data.splitlines():
        phase = re.match(r"^P([0-9A-F]{4})\s*=\s+([\w$]+)\s+equ\b", line, re.I)
        if phase and phase[2].lower() in allowed:
            name = phase[2].lower()
            actual = int(phase[1], 16)
            if name in expected and actual != expected[name]:
                raise ValueError(f"CCP/loader address mismatch in {path}: {name}={actual:04X}, expected {expected[name]:04X}")
            seen.add(name)
            print(f"Expected forward EQU phase diagnostic: {name}={actual:04X}")
            continue
        if re.match(r"^[A-Z](?:[0-9A-F]{4}\s|\s{2,})", line):
            raise ValueError(f"assembler diagnostic in {path}: {line}")
        if re.search(r"\b[1-9][0-9]*\s+ERROR(?:S|\(S\))?\b", line, re.I):
            raise ValueError(f"assembler errors in {path}: {line}")
    if path.name == "loader3.rel.log":
        required = {f"equ{i}" for i in range(1, 11)}
        if not required <= seen:
            raise ValueError(f"missing loader address diagnostics in {path}: {sorted(required - seen)}")


def prepare():
    work = BUILD / "work"
    copy_files(BASE / "dist", work)
    for name in ("cpm3.lib", "makedate.lib"):
        copy_cpm_text(BASE / "upstream" / name, work / name)
    print(f"CP/M 3 distribution and tools staged in {work}")


def core():
    work = BUILD / "core"
    if work.exists():
        shutil.rmtree(work)
    copy_files(BASE / "upstream", work)
    for source in (BASE / "upstream").iterdir():
        if source.suffix.lower() in (".asm", ".lib"):
            copy_cpm_text(source, work / source.name)
    shutil.copyfile(BASE / "core.mk", work / "Makefile")
    for name in TOOLS:
        shutil.copyfile(BASE / "dist" / name, work / name)
    # The selected upstream Makefile rules build the five core components.
    # Force fresh output rather than accidentally accepting prebuilt files.
    for name in CORE:
        (work / name).unlink(missing_ok=True)


def require_output(work, name):
    p = work / name
    if not p.is_file() or p.stat().st_size == 0:
        raise ValueError(f"missing or empty tool output: {p}")
    print(f"{name}: {p.stat().st_size} bytes")


def smoke(zxcc):
    work = BUILD / "smoke"
    work.mkdir(parents=True, exist_ok=True)
    for name in ("rmac.com", "link.com"):
        shutil.copyfile(BASE / "dist" / name, work / name)
    for name in ("smoke.rel", "smoke.prl"):
        (work / name).unlink(missing_ok=True)
    (work / "smoke.asm").write_bytes(cpm_text(b"        cseg\n        mvi a,42h\n        ret\n        end\n"))
    log = work / "smoke.rel.log"
    with log.open("wb") as out:
        subprocess.run([zxcc, "rmac.com", "smoke"], cwd=work, check=True, timeout=120, stdout=out, stderr=subprocess.STDOUT)
    print(log.read_text(errors="replace"))
    check_assembly_log(log)
    require_output(work, "smoke.rel")
    subprocess.run([zxcc, "link.com", "smoke", "+-[OP]"], cwd=work, check=True, timeout=120)
    require_output(work, "smoke.prl")
    prl = (work / "smoke.prl").read_bytes()
    if len(prl) < 259 or int.from_bytes(prl[1:3], "little") != 3 or prl[256:259] != bytes.fromhex("3e42c9"):
        raise ValueError("smoke.prl does not contain the expected three-byte program")
    print("RMAC/LINK smoke check passed: PRL contains MVI A,42H; RET.")


def main():
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true")
    group.add_argument("--prepare", action="store_true")
    group.add_argument("--core", action="store_true")
    group.add_argument("--check-core", action="store_true")
    group.add_argument("--smoke", metavar="ZXCC")
    group.add_argument("--check-asm-log", type=Path)
    args = parser.parse_args()
    if args.check_asm_log is not None:
        check_assembly_log(args.check_asm_log)
        return
    verify()
    if args.prepare:
        prepare()
    elif args.core:
        core()
    elif args.check_core:
        for name in CORE:
            require_output(BUILD / "core", name)
    elif args.smoke:
        smoke(args.smoke)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))

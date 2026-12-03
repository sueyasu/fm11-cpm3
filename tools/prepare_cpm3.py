#!/usr/bin/env python3
"""Verify pinned upstream bytes and stage isolated CP/M 3 work directories."""
import argparse
import hashlib
import json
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


def prepare():
    work = BUILD / "work"
    copy_files(BASE / "dist", work)
    for name in ("cpm3.lib", "makedate.lib"):
        shutil.copyfile(BASE / "upstream" / name, work / name)
    print(f"CP/M 3 distribution and tools staged in {work}")


def core():
    work = BUILD / "core"
    if work.exists():
        shutil.rmtree(work)
    copy_files(BASE / "upstream", work)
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
    (work / "smoke.asm").write_text("        cseg\n        mvi a,42h\n        ret\n        end\n", encoding="ascii")
    subprocess.run([zxcc, "rmac.com", "smoke"], cwd=work, check=True, timeout=120)
    require_output(work, "smoke.rel")
    subprocess.run([zxcc, "link.com", "smoke", "+-[OP]"], cwd=work, check=True, timeout=120)
    require_output(work, "smoke.prl")
    # DRI tools may not propagate assembler/linker diagnostics as exit status.
    print("RMAC/LINK output smoke check complete; inspect tool diagnostics above.")


def main():
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true")
    group.add_argument("--prepare", action="store_true")
    group.add_argument("--core", action="store_true")
    group.add_argument("--check-core", action="store_true")
    group.add_argument("--smoke", metavar="ZXCC")
    args = parser.parse_args()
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

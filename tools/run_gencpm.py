#!/usr/bin/env python3
"""Run GENCPM, mirror its output, and reject incomplete system generation."""
import argparse
from pathlib import Path
import re
import subprocess
import sys

from mk_cpm3_loader import stamp_ram_requirement


def run(directory, zxcc, timeout, banked, ram_kib=128):
    directory = directory.resolve()
    system = directory / "cpm3.sys"
    log = directory / "gencpm.log"
    system.unlink(missing_ok=True)
    # timeout retains the foreground terminal for ZXCC. Inherit stdin
    # so unexpected GENCPM questions can still be answered.
    command = ["timeout", "--foreground", f"{timeout}s", zxcc,
               "gencpm.com", "+-auto display"]
    try:
        with log.open("wb") as output:
            with subprocess.Popen(command, cwd=directory, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT) as proc:
                while True:
                    chunk = proc.stdout.read1(4096)
                    if not chunk:
                        break
                    output.write(chunk)
                    output.flush()
                    sys.stdout.buffer.write(chunk)
                    sys.stdout.buffer.flush()
                status = proc.wait()
        report = log.read_bytes()
        if status:
            raise ValueError(f"GENCPM exit status {status}")
        if re.search(rb"ERROR\s*:", report, re.IGNORECASE):
            raise ValueError("GENCPM reported an error")
        if b"CP/M 3.0 SYSTEM GENERATION DONE" not in report.upper():
            raise ValueError("GENCPM completion message missing")
        system.write_bytes(stamp_ram_requirement(system.read_bytes(), ram_kib, banked))
    except (OSError, ValueError, KeyboardInterrupt):
        system.unlink(missing_ok=True)
        raise


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory", type=Path, required=True)
    p.add_argument("--zxcc", default="zxcc")
    p.add_argument("--timeout", type=int, default=120)
    p.add_argument("--banked", action="store_true")
    p.add_argument("--ram-kib", type=int, default=128, choices=range(128, 1025, 128))
    args = p.parse_args()
    try:
        run(args.directory, args.zxcc, args.timeout, args.banked, args.ram_kib)
    except (OSError, ValueError) as exc:
        p.exit(1, f"GENCPM: {exc}\n")
    except KeyboardInterrupt:
        p.exit(130, "GENCPM interrupted\n")


if __name__ == "__main__":
    main()

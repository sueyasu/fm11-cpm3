# CP/M Plus for Fujitsu FM-11

Development port of Digital Research CP/M 3 (CP/M Plus) for the Fujitsu FM-11.

Targets: 6809+Z80 and 8088+Z80 only. V20 is not supported. The initial goal is a nonbanked system followed by a banked system using the FD2F middle 32 KiB window. No bootable CP/M 3 image is available yet.

The hardware foundation is imported from [fm11-cpm80 v0.2](https://github.com/sueyasu/fm11-cpm80/tree/v0.2) (commit 0da6a12371cb3df8b57658ca438a46b742d5febc). Imported source files preserve their original content and modes. The old CP/M 2.2 core and BIOS are retained as references, not the new OS. The old Makefile is retained as Makefile.cpm22-reference and is not an active build system; its V20 targets refer to deliberately omitted files. Existing docs and tests describe the imported CP/M 2.2 baseline, not verified CP/M 3 behavior.

See [porting plan](docs/cpm3-porting.md) and [CP/M 3 source integration](cpm3/README.md). Original FM-11 code is under MIT; see LICENSE and LICENSE.CPM for the imported CP/M 2.2 material.

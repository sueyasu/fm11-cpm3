# CP/M Plus for Fujitsu FM-11

Development port of Digital Research CP/M 3 (CP/M Plus) for the Fujitsu FM-11.

Targets: 6809+Z80 and 8088+Z80 only. V20 is not supported. The initial goal is a nonbanked system followed by a banked system using the FD2F middle 32 KiB window. No bootable CP/M 3 image is available yet.

The hardware foundation is imported from [fm11-cpm80 v0.2](https://github.com/sueyasu/fm11-cpm80/tree/v0.2) (commit 0da6a12371cb3df8b57658ca438a46b742d5febc). The old CP/M 2.2 core, BIOS and Makefile.cpm22-reference are reference material, not the new OS. Existing CP/M 2.2 docs and tests do not describe verified CP/M 3 behavior.

Stage 1-A: pinned CP/M 3 core sources, prebuilt modules and host tools imported from agn453/cpm3. Run `make check` and `make prepare`; see [host build instructions](docs/cpm3-build.md) for ZXCC and the core build.

See [porting plan](docs/cpm3-porting.md) and [CP/M 3 source integration](cpm3/README.md). Original FM-11 code is under MIT; see LICENSE, LICENSE.CPM and cpm3/upstream/LICENSE.html for CP/M material.

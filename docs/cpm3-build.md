# CP/M 3 host build environment

The core sources and prebuilt modules are pinned to agn453/cpm3 commit ee6123e8a528ce99c8c7b5295dd73e8dcad29e6b. Both BIOS modes and CPU families produce bootable 2D, 2HD and HDD images.

## Ubuntu

Install host dependencies:

    sudo apt install build-essential git python3 autoconf automake libtool libncurses-dev nasm z80asm

Install LWTOOLS (lwasm) and asm8080 separately and put them on PATH. The Makefile accepts LWASM, ASM8080, NASM, Z80ASM and ZXCC overrides.

Build ZXCC locally (no root installation required):

    git clone https://github.com/agn453/ZXCC.git
    cd ZXCC
    git checkout 44958c25cc06a15ebae43b1a8ab89b4895fa24a0
    ./update-configure.sh
    ./configure --prefix="$HOME/.local" --with-filetracker
    make
    make install
    export PATH="$HOME/.local/bin:$PATH"

Return to fm11-cpm3. The selected CP/M tools are staged in the working directory, which this ZXCC revision searches before its installed binary directory.

    make check
    make prepare
    make cpm3-tools-test

If zxcc is not on PATH, set ZXCC to its absolute executable path.

The smoke test assembles a minimal CSEG module with RMAC and links it as a PRL using LINK. It checks assembler diagnostics and verifies the PRL header and exact three-byte machine code. The legacy tools may print errors without a failing exit status; review their output. GENCPM runs during every runtime image build, with diagnostics and load-range checks.

## Core source rebuild

    make cpm3-core

This stages a separate directory (build/cpm3/core) and uses explicit core-only rules derived from upstream to rebuild bdos3.spr, bnkbdos3.spr, resbdos3.spr, cpmldr.rel and ccp.com. It requires ZXCC and a host C compiler (hexpat). The remaining standard utilities are supplied as pinned prebuilt binaries. Full source rebuild of the PL/M and PL/I utilities requires the original upstream distribution and additional tools (Thames/ISIS and PL/I); it is outside the FM-11 build.

Assembly sources and macro libraries are converted to CRLF in the generated working directories. The pinned imports remain byte-identical. RMAC 1.1 may merge LF-only source lines, emit diagnostics, or hang; assembly diagnostics are checked even when ZXCC returns zero.

Each RMAC/MAC/LINK invocation has a default 120-second timeout and a per-target log in build/cpm3/core. Exit status 124 means timeout. GNU timeout is invoked with --foreground so that ZXCC can configure the controlling terminal without receiving SIGTTOU from job control. A stopped (T) ZXCC process is not an assembler or linker computation hang. Use `make cpm3-core CPM_TIMEOUT=300` only if the logs indicate normal progress. The core work directory is recreated on each run; save logs before retrying. The imported development tools are inputs, never rebuilt.

Build outputs do not replace the pinned imported files. Compare rebuilt modules and tool diagnostics before using them. Run the smoke test locally after installing or changing host tools.

## Runtime images

    make test
    make boot-2d BANKED=1
    make boot8088-2hd BANKED=1
    make boot-hdd BANKED=1

BANKED defaults to 0. Omit RAM_KIB. Banked output goes to build/images/banked; nonbanked to build/images. Both CPU targets default to MULTI_SECTOR=0 (single-sector DMA). MULTI_SECTOR=1 is optional for comparison; its images go to build/multi1/images (banked: build/multi1/images/banked). Keyboard input is always interrupt-driven in the build: 6809 FIRQ/CWAI or 8088 IRQ without HLT. The runtime INKEY2 fallback remains if IRQ initialization fails. Run make test-native-irq for the selected DMA profile, or make test-variants for both. Do not run separate make processes against shared staging directories concurrently. Existing HDD images are never overwritten. See regression.md for the full matrix.

## Expected CCP/loader phase diagnostics

The original loader3.asm deliberately defines forward EQU symbols to expose the loader addresses. The checker permits only these known phase diagnostics in loader3.rel.log and ccp3.hex.log, requires all ten loader address diagnostics, and compares their values against the fixed CCP addresses in the imported ccp3.asm. Other assembler diagnostics remain fatal.


# CP/M 3 host build environment

Stage 1-A imports the core sources and prebuilt modules from agn453/cpm3 at ee6123e8a528ce99c8c7b5295dd73e8dcad29e6b. No FM-11 bootable CP/M 3 image is produced yet.

## Ubuntu

Install host dependencies:

    sudo apt install build-essential git python3 autoconf automake libtool libncurses-dev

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

The smoke test assembles a minimal CSEG module with RMAC and links it as a PRL using LINK. It checks assembler diagnostics and verifies the PRL header and exact three-byte machine code. The legacy tools may print errors without a failing exit status; review their output. GENCPM is staged but not yet exercised, because the FM-11 BIOS and configuration are not available.

## Optional source rebuild

    make cpm3-core

This stages a separate directory (build/cpm3/core) and uses explicit core-only rules derived from upstream to rebuild bdos3.spr, bnkbdos3.spr, resbdos3.spr, cpmldr.rel and ccp.com. It requires ZXCC and a host C compiler (hexpat). The remaining standard utilities are supplied as pinned prebuilt binaries. Full source rebuild of the PL/M and PL/I utilities requires the original upstream distribution and additional tools (Thames/ISIS and PL/I); it is outside Stage 1-A.

Assembly sources and macro libraries are converted to CRLF in the generated working directories. The pinned imports remain byte-identical. RMAC 1.1 may merge LF-only source lines, emit diagnostics, or hang; assembly diagnostics are checked even when ZXCC returns zero.

Each RMAC/MAC/LINK invocation has a default 120-second timeout and a per-target log in build/cpm3/core. Exit status 124 means timeout. GNU timeout is invoked with --foreground so that ZXCC can configure the controlling terminal without receiving SIGTTOU from job control. A stopped (T) ZXCC process is not an assembler or linker computation hang. Use `make cpm3-core CPM_TIMEOUT=300` only if the logs indicate normal progress. The core work directory is recreated on each run; save logs before retrying. The imported development tools are inputs, never rebuilt.

Build outputs do not replace the pinned imported files. Compare rebuilt modules and tool diagnostics before using them. This host build procedure and smoke test require local execution; they have not yet been exercised in this repository.

## Next

Stage 1-B implements the FM-11 loader BIOS, links it with CPMLDR.REL, and establishes the IPL/server loader handoff. Stage 1-C adds the runtime BIOS and GENCPM configuration, generates CPM3.SYS and boots CCP.COM.

## Expected CCP/loader phase diagnostics

The original loader3.asm deliberately defines forward EQU symbols to expose the loader addresses. The checker permits only these known phase diagnostics in loader3.rel.log and ccp3.hex.log, requires all ten loader address diagnostics, and compares their values against the fixed CCP addresses in the imported ccp3.asm. Other assembler diagnostics remain fatal.

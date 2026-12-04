# CP/M Plus for Fujitsu FM-11

Development port of Digital Research CP/M 3 (CP/M Plus) for the Fujitsu FM-11.

Targets: 6809+Z80 and 8088+Z80 only. V20 is not supported. The initial goal is a nonbanked system followed by a banked system using the FD2F middle 32 KiB window. The nonbanked 6809+Z80 2D/2HD system has been boot-tested; 8088+Z80 support is implemented and awaiting verification.

The hardware foundation is imported from [fm11-cpm80 v0.2](https://github.com/sueyasu/fm11-cpm80/tree/v0.2) (commit 0da6a12371cb3df8b57658ca438a46b742d5febc). The old CP/M 2.2 core, BIOS and Makefile.cpm22-reference are reference material, not the new OS. Existing CP/M 2.2 docs and tests do not describe verified CP/M 3 behavior.

Stage 1-A: pinned CP/M 3 core sources, prebuilt modules and host tools imported from agn453/cpm3. Run `make check` and `make prepare`; see [host build instructions](docs/cpm3-build.md) for ZXCC and the core build.

See [porting plan](docs/cpm3-porting.md) and [CP/M 3 source integration](cpm3/README.md). Original FM-11 code is under MIT; see LICENSE, LICENSE.CPM and cpm3/upstream/LICENSE.html for CP/M material.

## Boot images

Build with `make boot-2d`, `make boot-2hd`, `make boot8088-2d`, and `make boot8088-2hd` (sequentially). All final D88 and RAW images are written to `build/images/`. For the 8088 compatibility build, append `MULTI_SECTOR=0 CONSOLE_IRQ=0`; output goes to `build/compat/images/`. Diagnostic loader images use the same output directories. Build intermediates stay under `build/cpm3/`.

HDD images: `make boot-hdd` or `make boot8088-hdd`, with optional `HDD_MODEL=m2243b` (default m2233b). Output uses the same image directory; existing HDD files are not overwritten. HDD images use the .img extension.

### Memory requirement

Native layout supports 128 KiB or more. Build banked images with BANKED=1 (default RAM_KIB=128); optional RAM_KIB=256 registers additional banks. CPMLDR probes physical banks at cold boot and rejects a banked CPM3.SYS requiring more RAM than detected. Rebuild older banked CPM3.SYS files to add the RAM requirement. The default banked image (RAM_KIB=128) automatically enables directory hashing for all drives if at least 256 KiB is detected. Explicit larger RAM_KIB profiles remain available for diagnostics and do not use dynamic hash allocation. Additional RAM beyond the hash tables is currently unused. Nonbanked and banked images use separate output directories.

## RAW / D88 conversion

Use the same tool in either direction; the input extension selects the direction and the output name defaults to the same basename with the other extension. FM-11 2D and mixed-density 2HD geometry are detected automatically. Existing files are protected unless `--force` is specified.

```sh
python3 tools/raw2d88.py disk.raw disk.d88
python3 tools/raw2d88.py disk.d88 disk.raw
python3 tools/raw2d88.py --force build/images/fm11_cpm3_2d.raw
python3 tests/test_raw2d88.py
```

For RAW-to-D88, optionally use `--label "FM11 CPM3"`; use `--media 2d` or `--media 2hd` to require a particular geometry. D88-to-RAW sorts sectors by sector ID and rejects malformed or unsupported geometry, concatenated disks and error/deleted sectors. RAW retains sector data, not D88 metadata (label, write protection, density flags or physical sector order). HDD .img files are not supported by this tool.

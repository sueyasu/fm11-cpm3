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

Native layout supports 128 KiB through 1 MiB. Build banked images with `BANKED=1`; no RAM capacity option is needed. CPMLDR probes physical banks at cold boot and validates the minimum RAM requirement. The universal banked image automatically enables directory hashing and caches a pristine CCP in bank 2 when extra RAM is present. With 128 KiB, CCP is reloaded from disk as before. Reset to reload an updated CCP.COM. Nonbanked and banked images use separate output directories.

## Character devices

`DEVICE` reports CRT and TTY. CRT is local input/output; TTY is serial input/output at the firmware-selected baud rate (nominally 4800 bps). DEVICE supports routing but does not program the hardware baud clock. TTY supports the BIOS kernel's optional XON/XOFF mode. To restore the local console, use `DEVICE CONIN:=CRT` and `DEVICE CONOUT:=CRT` (enter commands on the currently selected console). MULTIO is advisory; the native track cache continues to handle 128-byte logical transfers for both BDOS variants.

## RAM disk

Banked systems with at least 256 KiB expose J: automatically. Capacity is 54–438 KiB before the 2 KiB directory reservation. Data survives warm boot but not cold boot or reset. `FORMAT J:` empties the directory (not a secure erase); `/S` and `/L` are not supported on J:. `MEM` reports its allocation and `SHOW J:` reports filesystem space.

## FORMAT

`FORMAT B:` (2D), `FORMAT F:` (2HD), `FORMAT I:` (HDD initialization) and `/L` (floppy only) are supported. `/S` additionally installs the matching IPL, native server, CPMLDR, CPM3.SYS and CCP.COM from the boot disk. The target must not be the boot/current drive. Use disposable media and confirm destructive operations. Utilities are not copied. Builds require asm8080 for FORMAT.COM in addition to z80asm; see docs/FORMAT.md.

## Date and time

`DATE` uses the FM-11 display subsystem 50 Hz timer. The software calendar starts at 1 January 1978 at cold boot; set the current date/time with `DATE SET`. Warm boot preserves the clock. No battery-backed RTC or host-clock synchronization is assumed. Standard CP/M 3 timestamp support is available on disks explicitly initialized for timestamps with INITDIR and SET; do not initialize valuable CP/M 2.2 disks without a backup.

## Memory information

Run `MEM` at the CP/M prompt to display detected physical RAM, system type, TPA size in bytes and whole KiB, active directory hashing and CCP cache, fixed physical bank, and logical bank allocation. MEM.COM is assembled with z80asm and included in every runtime boot image. It is read-only and requires the FM-11 BIOS memory-query extension (version 1). Free denotes middle-window RAM not allocated by this BIOS, not additional TPA. Native server/cache and fixed windows are not part of the bank allocation listing.

## RAW / D88 conversion

Use the same tool in either direction; the input extension selects the direction and the output name defaults to the same basename with the other extension. FM-11 2D and mixed-density 2HD geometry are detected automatically. Existing files are protected unless `--force` is specified.

```sh
python3 tools/raw2d88.py disk.raw disk.d88
python3 tools/raw2d88.py disk.d88 disk.raw
python3 tools/raw2d88.py --force build/images/fm11_cpm3_2d.raw
python3 tests/test_raw2d88.py
```

For RAW-to-D88, optionally use `--label "FM11 CPM3"`; use `--media 2d` or `--media 2hd` to require a particular geometry. D88-to-RAW sorts sectors by sector ID and rejects malformed or unsupported geometry, concatenated disks and error/deleted sectors. RAW retains sector data, not D88 metadata (label, write protection, density flags or physical sector order). HDD .img files are not supported by this tool.

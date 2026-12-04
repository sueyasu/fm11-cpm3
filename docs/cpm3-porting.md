# FM-11 CP/M 3 porting plan

## Scope and baseline

Support 6809+Z80 and 8088+Z80, 2D/2HD floppy and MDC HDD, existing CRT/serial console. Exclude V20. Preserve the native disk and console services wherever possible. Imported baseline is fm11-cpm80 v0.2 (0da6a12371cb3df8b57658ca438a46b742d5febc); old documentation and tests are reference material until adapted.

## Stage 1: nonbanked bring-up

Integrate a pinned CP/M 3 distribution, establish host-side generation tooling, implement loader BIOS and runtime BIOS, and boot 6809+Z80 from 2D through CPMLDR, CPM3.SYS and CCP.COM. Reuse native 128-byte logical-sector interface initially (DPB physical-sector parameters must agree); implement CP/M 3 drive/device tables and FLUSH. Do not reuse CP/M 2.2 extension vector offsets +33h/+36h/+39h, which overlap CP/M 3 standard entries. Replace fixed DC00/F200 system reload assumptions and adapt the image builder. Check reserved-track loader size before changing disk geometry. Test basic file operations and warm boot.

## Stage 2: supported hardware

Extend nonbanked port to 8088+Z80, 2HD and HDD boot/data. Retain existing FDC/MDC/DMA and native write-back cache; establish explicit flush and media-change contracts. Adapt FORMAT and test large HDD boundary accesses with disposable images. Verify standard and compatible ROMs and timed FDD mode.

## Stage 3: banked memory

FD2F selects physical 64 KiB bank number only for logical 4000-BFFF. Fixed low 0000-3FFF and high C000-FBFF are in physical bank 0 (6809) or 1 (8088). FC00-FFFF is I/O. Logical CP/M bank 0 maps to FD2F=1 (6809) or 0 (8088); logical bank 1 maps to FD2F=0 or 1 respectively. Additional banks 2 and 3 map directly with 256 KiB installed.

Provisional 256 KiB native layout: physical 20000-21FFF server/stack, 22000-23FFF expansion reserve, 2C000-2FFFF cache. The four middle windows 04000-0BFFF, 14000-1BFFF, 24000-2BFFF, 34000-3BFFF remain available to CP/M. Preserve fixed RAM, interrupt vectors and hardware apertures. 128 KiB support is a later goal requiring alternate non-overlapping native layout.

Implement SELMEM, SETBNK, MOVE/XMOVE and bank-aware mailbox/DMA translation. Split transfers at fixed/banked boundaries and 4 KiB MMR boundaries as needed. Validate fixed-low page zero aliasing, stack safety, GENCPM segment allocation, loader placement and common resident code. Do not allocate the fixed low window as independent OS-bank RAM. Verify physical RAM mapping and installed capacity rather than assuming all FD2F values are distinct. Target common base C000; actual top and TPA are determined by link/generation results, with mailbox reservation. 

## Stage 4: CP/M Plus features

DEVICE, time/date, optional physical-sector MULTIO, directory hashing and timestamps, FORMAT adaptation, regression tests and reproducible builds. Preserve data disk geometry where feasible and test CP/M 2.2 interoperability before enabling extended directory formats.

## Validation

No CP/M 3 build or boot has been performed at the baseline import. Keep the native server slot/stack/cache bounds explicit. Test both CPU targets, 2D/2HD/HDD, file I/O, warm boot, keyboard and serial, DMA errors, cache flush, and bank boundary copies. Physical hardware validation remains separate from emulator validation.

## Stage 1-B loader test

Run `make cpm3-loader-2d`. This links the rebuilt CPMLDR with the FM-11 loader BIOS at COM origin 0100h, assembles the existing IPL and a CP/M 3 variant of the native server, and produces RAW/D88 in build/cpm3/loader. The 2D filesystem remains OFF=2, 64 logical records/cylinder, 2 KiB blocks. Cylinder 1 contains a zero-padded 26-sector loader rather than the CP/M 2.2 payload. The diagnostic CPM3.SYS is not a real operating system: it verifies directory lookup, reads two descending load records to E080/E000, checks a marker, prints CPMLDR LOAD OK, and halts. For the negative case run tools/mk_cpm3_loader.py with the same arguments and --missing-system (use a different output directory); the loader should report failed to open CPM3.SYS. A real GENCPM output may be supplied with --system after runtime BIOS integration. Stage 1-C owns runtime BIOS, CCP and warm boot. The original server remains available without the CPM3_LOADER define.

## Stage 1-C nonbanked runtime

`make boot-2d` stages the upstream BIOS kernel for nonbanked operation, builds the FM-11 platform module and SCB, links BIOS3.SPR, runs GENCPM with the checked-in configuration and installs CPM3.SYS, CCP.COM and utilities on the 2D image. Output: build/images/fm11_cpm3_2d.d88 and .raw.

MEMTOP=FA leaves the FBxx mailbox and FC00-FFFF I/O region outside the generated system. The image builder checks the load header for nonbanked operation and range safety. The BIOS exposes A-D (2D), CRT and fixed-rate TTY, 128-byte logical sectors, native cache FLUSH, and reloads the 25-record CCP from A: on warm boot. No clock, bank switching, 2HD or HDD is advertised at this stage. GENCPM allocates the runtime disk buffers and allocation vectors. If AUTO DISPLAY asks unexpected questions, record the output and stop rather than accepting a banked or unsafe top-memory configuration.

Initial validation: boot to A>, DIR, SHOW, DEVICE, PIP TEST.COM=DIR.COM, DIR TEST.COM, ERASE TEST.COM, Ctrl-C warm boot, reboot and verify file persistence. Use a writable copy of the D88 image. Runtime boot and generated system configuration require emulator validation.

## Stage 2-A: 6809+Z80 2HD

Both runtime configurations expose A-D as 2D and E-H as 2HD, using the existing 128-byte mailbox sector interface. The 2HD DPB has SPT=104, BSH=5, BLM=31, EXM=3, DSM=242, DRM=127, AL0=80h, OFF=2, PSH=PSM=0. The existing 2HD IPL and server load the same CPMLDR payload from T1/H0; the loader maps its logical A to the native BOOTDRV and selects the corresponding DPB. Runtime CCP is reloaded from that boot drive, including on WBOOT after changing the current drive. GENCPM sets the CCP initial drive to A or E, respectively.

Run make boot-2d and make boot-2hd sequentially. The 2HD output is build/images/fm11_cpm3_2hd.d88 and .raw. All final images share build/images/. Diagnostic-only make cpm3-loader-2hd is available. Do not boot with another bootable disk taking precedence. Test 2HD-only cold boot to E>, DIR, PIP, warm boot and persistence, then attach both media and test cross-drive copies. The mixed-density raw format has no padding. Original CPMLDR signon remains unchanged.

## Stage 2-B: 8088+Z80

The shared loader and runtime BIOS query mailbox command 0Bh to select the native CPU's fixed RAM bank (0 for 6809, 1 for 8088). No separate Z80 system binaries are necessary. The 8088 native server loads the 26-sector CPMLDR at physical 10100h and enters Z80 logical 0100h through the reset jump; the second 2D side starts at 11100h. The old CP/M 2.2 warm reload request is rejected in CP/M 3 mode. Native IPLs, FDC/DMA, cache, serial and interrupt-driven console are reused.

Run `make boot8088-2d` and `make boot8088-2hd` sequentially (NASM required). Images are in build/images/fm11_cpm3_8088_2d.d88 and fm11_cpm3_8088_2hd.d88, with matching RAW files. Optional MULTI_SECTOR=0 CONSOLE_IRQ=0 selects the older emulator compatibility paths and the separate build/compat/images/ directory. Diagnostic-only targets are cpm3-loader8088-2d and cpm3-loader8088-2hd. 6809 and 8088 targets share build/images/. Test A>/E> boot, file copies in both directions, Ctrl-C on the nonboot drive and persistence after reset. HDD and V20 are outside this stage.

### Image output directories

All boot and diagnostic image targets write only their final RAW and D88 files to `build/images/`, or `build/compat/images/` when MULTI_SECTOR=0 CONSOLE_IRQ=0. Intermediate CPMLDR, BIOS and GENCPM products remain under build/cpm3/. The flags affect the 8088 native code; the 6809 server still uses its existing implementation. Mixed flag combinations use their own multi*-irq* directories. Existing image filenames are unchanged. Old output directories from previous revisions are not migrated automatically.

## Stage 2-C: HDD

Both native processors use the existing HDD IPL and LBA26 CPMLDR payload. I: uses 16 KiB blocks, 512 directory entries, 64 records per side-track and a reserved cylinder. The loader and runtime query native geometry (mailbox 06h); GENCPM reserves allocation-vector capacity for the largest supported model (DSM=4102), then runtime adjusts DSM and OFF before login. A missing HDD is omitted from the runtime drive table at cold boot. HDD attachment/model changes require a cold restart.

Run make boot-hdd or make boot8088-hdd, optionally HDD_MODEL=m2243b (default m2233b). Final images are build/images/fm11_cpm3_m2233b.img and fm11_cpm3_8088_m2233b.img. Existing HDD images are never overwritten; move them aside before regenerating. Boot with the corresponding CPU and HDD model. Expect I>, test DIR, SHOW, PIP, Ctrl-C and persistence; also boot from floppy with an attached HDD and copy files across drives. Use disposable images for capacity tests. FORMAT remains Stage 4.

HDD images are raw 256-byte records with the .img extension, as in fm11-cpm80. In the emulator, set the HDD path in Settings, enable the HDD boot DIP if booting from HDD, then Apply and Reset. Selecting a path alone does not apply pending settings.

## Stage 3-A: native memory relocation

Both CPU variants now require at least 256 KiB for the native layout. The native server and stack occupy physical 20000h–21FFFh and the two 8 KiB cache windows occupy 2C000h–2FFFFh. The 6809 server retains its D000h–EFFFh logical mapping; the 8088 server uses segment 2000h. All three IPLs use DMA bank 2 for the native server. The Z80 system remains nonbanked and its fixed-bank DMA and mailbox are unchanged. Disk geometry and final image paths are unchanged. Do not boot these images with 128 KiB until the alternate layout is implemented; there is no capacity check yet. Validate both native processors on all three boot media at 256 KiB and 1 MiB, including cross-drive copies and persistence. Bank selection and bank-aware data transfers follow in Stage 3-B.

## Stage 3-B: bank-aware logical I/O and MOVE

The CP/M 3 platform BIOS now implements physical bank translation, SELMEM through ?bank, and one-shot XMOVE/MOVE. Nonbanked generation keeps logical bank 0 in the fixed physical bank; banked generation must set bankmode=1 and place the resident move code, state and stack in common memory. FBF3h carries the physical DMA bank, independently of execution bank. Both native services split logical record copies at fixed/middle window boundaries. The loader and ordinary nonbanked builds continue to use the original bank. Raw FORMAT commands are not bank-aware. Capacity detection, actual banked GENCPM configuration and full banked boot are not part of this step.

Build the read-only diagnostic with make banktest (z80asm). Copy build/cpm3/tests/BANKTEST.COM to a writable copy of the new boot image using cpmtools or PIP. Run BANKTEST after booting the nonbanked system with at least 256 KiB. It compares the same boot-drive record read into fixed low RAM and into physical bank 2 at 5001h, 3FC1h, 5FC1h and BFC1h, with the CPU in its fixed bank during native requests. It restores all target bytes and the execution bank before returning. Expected: BANKTEST PASS. It does not write to disk or validate the future banked GENCPM layout. Repeat on both native processors and all boot media.

The make banktest target also builds MOVETEST.COM and BANKWRITE.COM. MOVETEST calls BIOS SELMEM/XMOVE/MOVE directly from fixed low RAM and checks three independent banks, restored execution bank, advanced pointers, same-bank transfers, and one-shot XMOVE including zero count. BANKWRITE creates B3TEST.$$$ in the current drive/user (refuses to overwrite), checks its allocation and original record before direct BIOS writes, uses SETDMA then SETBNK=2 at the four boundary test addresses, flushes and invalidates native cache before readback, restores the original record and deletes the temporary file on success. Run only on disposable writable media with the nonbanked system and >=256 KiB. On failure retain B3TEST.$$$ for diagnosis. Test both CPU configurations and each media type. Raw FORMAT API remains a Stage 4 concern.

## Stage 3-C: initial banked system generation

Use BANKED=1 with any of the six boot targets. Images are separated under build/images/banked (or the corresponding compatibility directory). GENCPM receives COMBAS=C0 and two independent buffer segments 4000-BFFF in banks 2 and 3; the low fixed window is not advertised as independent memory. Hashing is initially disabled. The staged CPMLDR selects the opposite physical bank only when a banked payload exists; both loader code and stack remain in fixed low memory. The image builder rejects resident payload below C000 and banked payload outside 4000-BFFF. Do not run the Stage 3-B destructive-memory diagnostics on the banked system, since banks 2/3 are now allocated. Validate GENCPM display, cold boot, DIR, SHOW, PIP, WBOOT and persistence. Initial generation is experimental; automatic capacity detection and additional banks remain Stage 3-D.

## Stage 3-D: 128 KiB native layout

Native server and stack now use opposite-bank offsets 2000-3FFF; cache uses C000-FFFF. 6809 physical 12000-13FFF and 1C000-1FFFF, 8088 physical 02000-03FFF and 0C000-0FFFF. Neither overlaps the fixed Z80 windows or either middle bank. The 8088 IVT remains below 0400 and relocated IPL below 2000. All IPLs and DMA bounce/cache paths use the new layout. BANKED=1 defaults to RAM_KIB=128: GENCPM gets only bank 0 4000-7FFF; other banks are disabled for allocation. RAM_KIB=256 (or a supported larger size) registers extra 32 KiB windows. Use only images generated for no more RAM than installed; runtime detection is not implemented yet. Test 128 KiB and 256 KiB with both CPU variants and all media. Stage 3-B diagnostics require nonbanked images and >=256 KiB.

### Cold-boot RAM validation

CPMLDR probes physical banks 0..15 through FD2F at 4000/4001, checking distinct signatures in all accepted banks, stopping at the first missing/aliased bank and restoring bytes in reverse order. FBF2 contains the contiguous physical bank count (one bank = 64 KiB). The loader restores the fixed bank and DMA bank before disk access. GENCPM output receives the FM11 signature and minimum bank count in load-record bytes 6..10; the loader validates it before loading either payload. Old untagged banked systems must be rebuilt; nonbanked systems do not need a tag. RAM_KIB remains a build-time allocation choice; this change does not dynamically relocate GENCPM buffers. Test 128 KiB images on 128/1024 KiB, and 256 KiB images on 128 KiB (reject) and >=256 KiB (boot). No change to normal signon.

### Universal banked image: dynamic directory hashing

The default BANKED=1 RAM_KIB=128 system has no GENCPM allocations in banks 2..15. At cold boot, ?init checks FBF2; if at least three physical banks are detected, it sets the DPH hash address (offset 22) and bank (offset 24) for A:I. A:H each reserve 0200h at 4000h,4200h,...,4E00h; I reserves 0800h at 5000h. All tables are in logical bank 2, end exclusive 5800h. DRI BDOS builds and updates them on login, relogin and directory changes; no BDOS changes. On 128 KiB the original FFFFh hash sentinel remains. Larger explicit RAM_KIB builds retain their GENCPM allocations and disable the dynamic path to avoid collisions. Physical sectors exposed to CP/M are 128 bytes (PSH/PHM zero), so allocating more BDOS data deblocking buffers is not beneficial for ordinary file transfers; native physical cache is separate. Unused bank space remains free for future features. Verify DIR/PIP/REN/ERA, repeated login, disk change and HDD on disposable copies at 128, 256 and 1024 KiB on both CPU variants. WBOOT must not reinitialize hash pointers.

### Universal banked build and CCP cache

All banked builds now use the 128 KiB GENCPM layout. Do not specify RAM_KIB (128 is accepted for compatibility; other values are rejected by Make). The loader retains capacity detection and the minimum requirement tag. When bank 2 exists, cold boot loads CCP.COM normally, closes the file and restores user/drive, then saves its 25 records (0C80h bytes) from fixed 0100h to bank 2 at 5800h–647Fh. This is disjoint from the hash tables at 4000h–57FFh. Warm boot flushes native cache before restoring CCP, restores the execution bank, and resets BDOS multisector count and DMA. No disk CCP reads on this path. The cache-valid byte is cleared on every cold boot; reset after changing CCP.COM. On 128 KiB and nonbanked builds the disk reload path is unchanged. Test both CPUs on all boot media, with 128/256/1024 KiB, repeat WBOOT after transient programs, verify user/drive retention and disk persistence. Banked memory beyond these allocations remains free.

### MEM.COM

The first reserved BIOS vector (base+90) points to a JMP followed by `FM11MEM` and version byte 1. The routine returns A flags (banked/hash/CCP = bits 0/1/2), B physical bank count, C fixed physical bank; it does not change banks or perform I/O. MEM checks the signature before calling, reads the BDOS entry address at page zero +6 for the TPA upper boundary, and reports the version-1 logical allocation. The command is built with z80asm and packaged for all runtime media. Test both builds at 128 and 1024 KiB; an old BIOS should report unsupported, not execute the reserved vector.

## Stage 4-A: DEVICE and logical MULTIO contract

Correct TTY CHRTBL mode to input/output/serial (0Bh), not software-selectable baud. DEVINI restores fixed characteristics and preserves TTY XON/XOFF selection without resetting the USART. Mask redirection vectors to the two installed devices before scanning; unassigned input returns EOF (1Ah), status is not ready, and unassigned output is discarded. Out-of-range direct device calls do not alias the TTY. Keep the blocking fast path for single CRT/TTY input and polling for combined input. MULTIO takes count in C (not A) and records it as a hint; each READ/WRITE remains a single 128-byte record as required by the DRI BDOS call sequence. Native cache handles physical-sector coalescing; no change to DPB or media geometry. Test DEVICE displays, CRT/TTY redirection, multi-device input/output, AUX/LST and PIP of a file larger than a track on both CPU and BIOS modes. Clock/timestamps and FORMAT are subsequent Stage 4 work.

## Stage 4-B: software calendar and TIME

TIME uses SCB @DATE/@HOUR/@MIN/@SEC, C=0 read and C=FF set, preserving caller registers. At cold boot native command 19h sets display timer 3Dh mask 19h (control, countdown, reload) to zero, giving a free-running 32-bit downcounter. Command 18h snapshots 3Eh and returns bytes +13..16 in mailbox FBFA..FBFD. The BIOS computes modulo-2^32 deltas, retains fractional 50 Hz ticks and divides by 50/60/60/24 to update the calendar, with BCD conversion for SCB. Initial date is day 1 (1978-01-01); DATE SET establishes current time. No host RTC dependency. Sampling gap must be less than one counter wrap (~994 days); warm boot preserves state. Standard BDOS timestamps are opt-in using INITDIR and SET on scratch disks; disk geometry unchanged. Test DATE SET, DATE, DATE C, minute and midnight rollover, leap date, Ctrl-C, timestamp creation/update in both BIOS modes and CPUs. Native slot size and physical hardware timer behavior require validation.

## Stage 4-C: FORMAT

Use reserved BIOS vector +93 for signed FM11RAW v1 native operations 07h–0Bh. Reuse physical format and reserved-track installer; replace CP/M 2.2 system signature with CPMLDR 31h. /S also reads both source files before destroying target, then resets BDOS and copies CPM3.SYS and CCP.COM in user zero using 128-byte records. Cold BIOS sets SCB CCP drive at offset 13h from BOOTDRV to allow cross-media boot. FORMAT checks TPA workspace, refuses current/boot disk, verifies reserved writes, and is included in all runtime images. Structural test only; runtime validation on disposable media required.

## Stage 4-C2: J: RAM disk

Banked only. Eleven 2 KiB blocks in bank 2 at 6800h–BFFFh plus sixteen per bank 3..15. The 6480h–67FFh gap is left unused to align blocks. Maximum DSM=218 (438 KiB); runtime shrinks it to detected capacity. Directory 64 entries, one 2 KiB block, OFF=0, SPT=16, CKS=0, no hash. GENCPM reserves maximum allocation vector and directory buffers. Cold initialization clears the directory, WBOOT preserves it. READ/WRITE stage records through a common 128-byte buffer using LDIR twice, without native service or changing BDOS bank state. FORMAT J: clears directory via raw API v2 command 0Ch, no /S or /L. MEM v2 returns RAM disk KiB in HL. Native server unchanged.

## Stage 4-D: release regression

User verified Stage 4-C2 including RAM disk capacity, reads/writes, command execution, WBOOT, FORMAT and reset. Reported banked TPA decreased from 59K to 58K, accepted. Host regression target and sequential release build matrix added. See regression.md for remaining final validation; physical hardware not yet verified. No BIOS or native runtime changes in this step.

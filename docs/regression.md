# Release regression checklist

Run `make test`, then `make cpm3-tools-test` and `make release-builds`. The latter builds twelve standard images sequentially. Preserve existing HDD images before running; output paths are documented in README. FORMAT asset checks and loader/system size checks run during builds. Host tests model geometry and validate image headers; they are not CPU emulation tests.

## Emulator matrix

- Both 6809+Z80 and 8088+Z80, BANKED=0 and 1, 2D/2HD/HDD boot.
- Banked RAM: 128, 256, 1024 KiB (intermediate capacities optional); MEM, TPA, J: presence and capacity. Nonbanked: J: absent, no RAM probe or Detected RAM sign-on, MEM reports Not checked and still reports TPA. Test with FD2F bank switching unavailable on 6809+Z80.
- Standard and compatible ROM combinations, fast and timed FDD; compare MULTI_SECTOR=1 if needed. Both CPU targets use interrupt-driven keyboard input. Run `make test-variants` to check both native DMA profiles.
- DIR, PIP, REN, ERA, TYPE, ED, repeated warm boot; file persistence after reset, both floppy families and HDD. Use scratch disks.
- DEVICE CRT/TTY input/output, simultaneous output, cursor and editor keys, serial input.
- DATE SET, DATE C, midnight rollover, warm boot retention; INITDIR and SET timestamp tests on disposable disk.
- FORMAT B:, F:, I:, J:, /S across media and boot installed target; cancel and boot/current-drive refusal; J: rejects /S and /L.
- J: copy and execute COM files, fill disk, check other drives, WBOOT retention, FORMAT and cold boot clear. Expected capacity 54 KiB at 256 KiB, 438 KiB at 1 MiB, including 2 KiB directory.
- RAW/D88 round trip; HDD M2233B and M2243B geometry.

Never run legacy BANKTEST/MOVETEST/BANKWRITE on the banked runtime: their scratch locations can overwrite live allocations. Keep CP/M 2.2 reference tests separate from CP/M 3 validation.

Stage 3 and Stage 4 functional tests were reported successful by the maintainer, including RAM disk tests and 58K banked TPA. This checklist is for final regression, not a claim that every combination has been retested. Physical FM-11 hardware testing remains outstanding.


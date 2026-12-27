# FORMAT.COM for FM-11 CP/M 3

Supported on 6809+Z80 and 8088+Z80, banked and nonbanked. V20 is not supported.

```text
FORMAT B:
FORMAT F: /L
FORMAT I:
FORMAT B: /S
FORMAT F: /S
FORMAT I: /S
FORMAT J:
```

A–D are 2D, E–H are 2HD, I or HDD is the MDC HDD. Floppy format writes all tracks, E5 fill. HDD initializes reserved cylinder and 16 KiB directory, not a secure erase. /L is floppy only. Boot and current drives are refused. J: is available only on banked systems with additional RAM; FORMAT J: clears its directory and rejects /S and /L. Confirmation required. /S reads native server and CPMLDR from actual boot disk and checks both system files before formatting. It installs a target-specific IPL, verifies physical boot writes, and copies CPM3.SYS and CCP.COM in user 0 through BDOS. Utilities are not copied. Cold boot sets CCP default drive from actual BOOTDRV, not GENCPM source medium.

Build with make boot-2d BANKED=1 (or other boot target); FORMAT.COM is automatically included. make cpm3-commands builds it separately using asm8080 and both native IPL families; both native IPL families use single-sector FDD DMA. Structural asset test runs automatically. Raw extension BIOS base+93, signature FM11RAW version 2. Physical transfers use the fixed physical bank, which contains the TPA in either BIOS mode. The utility checks its workspace against the current BDOS entry. Old CP/M 2.2 RAW API offsets are not used.

Test on scratch B:, F:, I: from A:, then boot installed media as A:, E:, I: respectively. Test cross-media /S, normal format, /L, refusal of boot/current drive, cancellation, copy files and persistence. Repeat both CPU families and BIOS modes. Do not use old FORMAT.COM on CP/M 3.

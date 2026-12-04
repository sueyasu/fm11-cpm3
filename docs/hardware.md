# FM-11 CP/M 3 hardware layout

Only 6809+Z80 and 8088+Z80 are supported. The native processor owns FDC, MDC, DMA, serial and display subsystem services. Z80 runs CP/M 3 and switches ownership via FD05 bit 0.

| Z80 logical address | Mapping |
| --- | --- |
| 0000-3FFF | Fixed physical bank |
| 4000-BFFF | FD2F low four bits select physical 64 KiB bank |
| C000-FBFF | Fixed physical bank |
| FC00-FFFF | I/O |

Fixed physical bank is 0 on 6809 and 1 on 8088. Nonbanked logical bank 0 maps to the fixed physical bank; banked logical bank 0 maps to the other bank, logical bank 1 to the fixed bank. Banks 2..15 map directly. CPMLDR detects independent physical banks and stores the count at FBF2; FBF3 is physical DMA bank, FBF4 boot drive, FBF5 boot family, FBF6-FBFF native request mailbox.

| Native allocation | 6809 physical | 8088 physical |
| --- | --- | --- |
| Server and stack | 12000-13FFF | 02000-03FFF |
| Two 8 KiB cache windows | 1C000-1FFFF | 0C000-0FFFF |

6809 logical D000-E7FF is the 6 KiB server slot; E800-EFFF is stack. MMR page C maps guest/cache pages for transfers. 8088 native segment 0200h and fixed guest segment 1000h are distinct. Native transfers handle logical bank boundaries; 6809 also handles 4 KiB MMR boundaries.

A-D: Mini FDC FD18 (2D), E-H: Standard FDC FD30 (2HD), I: MDC HDD, J: optional banked RAM disk. RAM disk uses bank 2:6800-BFFF and banks 3..15:4000-BFFF. Bank 2:4000-57FF holds hashes, 5800-647F CCP cache. No native server changes for J:.

Local keyboard waits use native FIRQ or PIC IRQ3 with polling fallback. Serial uses USART0. DATE uses display timer commands 3D/3E at 50 Hz. No physical calendar RTC or host time synchronization is assumed.

See cpm3-porting.md for implementation history and regression.md for current verification scope. Older CP/M 2.2 hardware and protocol documents are reference material only.

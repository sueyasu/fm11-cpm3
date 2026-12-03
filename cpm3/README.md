# CP/M 3 components

Reserved for the CP/M 3 loader BIOS and runtime BIOS, system generation inputs and upstream OS integration. No CP/M 3 source or binary has been imported yet.

Candidate upstream: https://github.com/agn453/cpm3 ; original distribution: https://www.cpm.z80.de/source.html . Before import, identify a pinned revision, check provenance and license terms, and determine the RMAC/LINK/GENCPM toolchain. Keep upstream sources unmodified wherever possible and separate FM-11-specific BIOS code. Retain 8080-compatible instructions where practical; both supported targets use Z80.

The existing cpm22 directory is a reference baseline, not a substitute for CP/M 3 BDOS or CCP.

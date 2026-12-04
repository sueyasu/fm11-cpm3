# CP/M 3 components

Upstream: [agn453/cpm3](https://github.com/agn453/cpm3/tree/ee6123e8a528ce99c8c7b5295dd73e8dcad29e6b), pinned at ee6123e8a528ce99c8c7b5295dd73e8dcad29e6b.

- upstream/: selected original assembly sources, libraries, core build rules and license notices. The full PL/M and PL/I utility build dependencies are intentionally not imported.
- dist/: original prebuilt core modules, development tools and selected standard utilities.
- import-manifest.json: original paths, sizes and Git blob hashes of every imported file.

Use `make check` to verify the imported bytes and `make prepare` to stage the distribution in build/cpm3/work. Use `make cpm3-tools-test` to exercise RMAC/LINK under ZXCC. The runtime build invokes `make cpm3-core`, which rebuilds the five core modules from assembly using the original selected Makefile rules, ZXCC and a host C compiler. See docs/cpm3-build.md.

The CP/M rights notice is in upstream/LICENSE.html. The upstream repository's separate license is retained in upstream/UPSTREAM-LICENSE. Neither changes the license of FM-11-specific code.

FM-11 loader BIOS, runtime BIOS and GENCPM configuration are in fm11/. The build stages platform adaptations without modifying pinned upstream sources. The imported cpm22 directory remains a reference baseline.

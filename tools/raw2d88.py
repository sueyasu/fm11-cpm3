#!/usr/bin/env python3
"""Convert single-disk FM-11 2D/2HD RAW and D88 images in both directions."""
import argparse
from pathlib import Path
import struct
import sys

import mk2d_d88
import mk2hd_d88

FORMATS = {"2d": mk2d_d88, "2hd": mk2hd_d88}
MEDIA = {0x00: "2d", 0x20: "2hd"}
HEADER = 0x2b0
SECTOR_HEADER = struct.Struct("<BBBBHBBB5sH")


def raw_to_d88(raw, media=None, label=None):
    matches = [name for name, fmt in FORMATS.items()
               if len(raw) == fmt.RAW_SIZE]
    if media is not None:
        matches = [name for name in matches if name == media]
    if len(matches) != 1:
        raise ValueError(f"unsupported FM-11 RAW size: {len(raw)} bytes"
                         + (f" for {media}" if media else ""))
    name = matches[0]
    return bytes(FORMATS[name].make_d88(raw, label if label is not None
                                        else f"FM11 {name.upper()}"))


def d88_to_raw(data, media=None):
    if len(data) < HEADER:
        raise ValueError("truncated D88 header")
    name = MEDIA.get(data[0x1b])
    if name is None or (media is not None and name != media):
        raise ValueError(f"unsupported or mismatched D88 type: {data[0x1b]:02x}")
    size = struct.unpack_from("<I", data, 0x1c)[0]
    if size != len(data):
        raise ValueError("D88 size mismatch (multi-disk files are not supported)")
    fmt = FORMATS[name]
    offsets = struct.unpack_from("<164I", data, 0x20)
    count = fmt.D88_TRACK_COUNT
    if any(offsets[count:]):
        raise ValueError("unexpected extra D88 tracks")
    tracks = offsets[:count]
    if len(set(tracks)) != count or any(o < HEADER or o >= size for o in tracks):
        raise ValueError("missing, duplicate or invalid D88 track offset")
    ordered = sorted(tracks)
    ends = dict(zip(ordered, ordered[1:] + [size]))
    raw = bytearray()
    for index, start in enumerate(tracks):
        cyl, head = divmod(index, fmt.HEADS)
        expected_size = fmt.sector_size(cyl, head) if name == "2hd" else fmt.SECTOR_SIZE
        expected_n = 3 if name == "2hd" else 1
        spt = fmt.SECTORS_PER_SIDE
        sectors = {}
        pos, end = start, ends[start]
        for _ in range(spt):
            if pos + SECTOR_HEADER.size > end:
                raise ValueError(f"C{cyl}/H{head}: truncated sector header")
            c, h, r, n, total, density, deleted, status, _, length = SECTOR_HEADER.unpack_from(data, pos)
            pos += SECTOR_HEADER.size
            if (c, h, n, total, length) != (cyl, head, expected_n, spt, expected_size):
                raise ValueError(f"C{cyl}/H{head}/R{r}: unexpected geometry")
            if not 1 <= r <= spt or r in sectors:
                raise ValueError(f"C{cyl}/H{head}/R{r}: invalid or duplicate sector ID")
            if density != 0:
                raise ValueError(f"C{cyl}/H{head}/R{r}: non-MFM sector")
            if deleted or status:
                raise ValueError(f"C{cyl}/H{head}/R{r}: deleted/error sector cannot be represented losslessly in RAW")
            if pos + length > end:
                raise ValueError(f"C{cyl}/H{head}/R{r}: truncated sector data")
            sectors[r] = data[pos:pos + length]
            pos += length
        if pos != end:
            raise ValueError(f"C{cyl}/H{head}: unexpected trailing track data")
        for r in range(1, spt + 1):
            raw.extend(sectors[r])
    if len(raw) != fmt.RAW_SIZE:
        raise ValueError("unexpected converted RAW size")
    return bytes(raw)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("input", type=Path)
    p.add_argument("output", type=Path, nargs="?")
    p.add_argument("--media", choices=FORMATS, help="require this disk geometry")
    p.add_argument("--label", help="ASCII D88 label (maximum 16 characters)")
    p.add_argument("-f", "--force", action="store_true", help="overwrite output")
    args = p.parse_args(argv)
    try:
        suffix = args.input.suffix.lower()
        if suffix not in (".raw", ".d88", ".d77"):
            raise ValueError("input extension must be .raw, .d88 or .d77")
        to_d88 = suffix == ".raw"
        output = args.output or args.input.with_suffix(".d88" if to_d88 else ".raw")
        if output.resolve() == args.input.resolve():
            raise ValueError("input and output must be different files")
        if output.exists() and not args.force:
            raise FileExistsError(f"{output} already exists; use --force to overwrite")
        if not to_d88 and args.label is not None:
            raise ValueError("--label applies only to RAW-to-D88 conversion")
        data = args.input.read_bytes()
        converted = (raw_to_d88(data, args.media, args.label) if to_d88
                     else d88_to_raw(data, args.media))
        with output.open("wb" if args.force else "xb") as f:
            f.write(converted)
        print(f"{args.input} ({len(data)} bytes) -> {output} ({len(converted)} bytes)")
    except (OSError, ValueError) as exc:
        p.exit(1, f"{p.prog}: {exc}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())

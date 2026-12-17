#!/usr/bin/env python3
"""Writes the .DS_Store that gives the installer window its size, background and icon positions.

Usage: layout.py <volume name> <output file>

Finder can write this file too, but it needs permission to be scripted and puts the name of the person
who built it inside.
"""
import plistlib
import struct
import sys

WIDTH, HEIGHT, TITLE_BAR = 640, 400, 32
ICON_SIZE = 128
POSITIONS = {"Trackheart.app": (160, 184), "Applications": (480, 184)}
BACKGROUND = (".background", "background.tiff")


def alias(volume):
    """An old-style alias to the background picture, which Finder looks up by its path."""
    folder, name = BACKGROUND

    def pascal(text, size):
        raw = text.encode()[: size - 1]
        return bytes([len(raw)]) + raw.ljust(size - 1, b"\0")

    def wide(text):
        return struct.pack(">H", len(text)) + text.encode("utf-16-be")

    tags = [
        (0, folder.encode()),
        (2, f"{volume}:{folder}:{name}".encode()),
        (14, wide(name)),
        (15, wide(volume)),
        (18, f"/{folder}/{name}".encode()),
        (19, f"/Volumes/{volume}".encode()),
    ]
    body = struct.pack(">HH", 2, 0) + pascal(volume, 28) + struct.pack(">I2sHI", 0, b"H+", 5, 0)
    body += pascal(name, 64) + struct.pack(">II4s4shhIH10x", 0, 0, b"", b"", -1, -1, 0, 0)
    for tag, value in tags:
        body += struct.pack(">hH", tag, len(value)) + value + b"\0" * (len(value) % 2)
    body += struct.pack(">hH", -1, 0)
    return struct.pack(">4sH", b"", len(body) + 6) + body


def records(volume):
    def blob(value):
        return b"blob" + struct.pack(">I", len(value)) + value

    def plist(value):
        return blob(plistlib.dumps(value, fmt=plistlib.FMT_BINARY))

    window = {
        "WindowBounds": f"{{{{300, 240}}, {{{WIDTH}, {HEIGHT + TITLE_BAR}}}}}",
        "ContainerShowSidebar": False,
        "ShowPathbar": False,
        "ShowSidebar": False,
        "ShowStatusBar": False,
        "ShowTabView": False,
        "ShowToolbar": False,
    }
    icons = {
        "viewOptionsVersion": 1,
        "arrangeBy": "none",
        "backgroundType": 2,
        "backgroundImageAlias": alias(volume),
        "backgroundColorRed": 1.0,
        "backgroundColorGreen": 1.0,
        "backgroundColorBlue": 1.0,
        "gridOffsetX": 0.0,
        "gridOffsetY": 0.0,
        "gridSpacing": 100.0,
        "iconSize": float(ICON_SIZE),
        "labelOnBottom": True,
        "showIconPreview": True,
        "showItemInfo": False,
        "textSize": 13.0,
    }
    found = [
        (".", b"bwsp", plist(window)),
        (".", b"icvp", plist(icons)),
        (".", b"vSrn", b"long" + struct.pack(">I", 1)),
    ]
    for name, (x, y) in POSITIONS.items():
        found.append((name, b"Iloc", blob(struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000))))
    return sorted(found, key=lambda record: (record[0].lower(), record[1]))


def store(entries):
    """Packs the records into Finder's file format: one page of records inside a block allocator."""
    page = struct.pack(">II", 0, len(entries))
    for name, kind, value in entries:
        page += struct.pack(">I", len(name)) + name.encode("utf-16-be") + kind + value
    sizes = {0: 2048, 1: 32, 2: 4096}
    assert len(page) <= sizes[2]
    # Every block starts at a multiple of its own size. The lowest five bits hold the size as a power of 2.
    offsets = {1: 32, 0: 2048, 2: 4096}
    addresses = [offsets[block] | (sizes[block].bit_length() - 1) for block in range(3)]
    root = struct.pack(">II", 3, 0) + struct.pack(">256I", *addresses, *[0] * 253)
    root += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)
    # The unused blocks, by size: what is left between and after the three above.
    free = {6: [64], 7: [128], 8: [256], 9: [512], 10: [1024]}
    free.update({power: [1 << power] for power in range(13, 31)})
    for power in range(32):
        spots = free.get(power, [])
        root += struct.pack(f">I{len(spots)}I", len(spots), *spots)
    description = struct.pack(">IIIII", 2, 0, len(entries), 1, 4096)

    data = bytearray(offsets[2] + sizes[2])
    for block, content in ((0, root), (1, description), (2, page)):
        data[offsets[block] : offsets[block] + len(content)] = content
    header = struct.pack(">4sIII", b"Bud1", offsets[0], sizes[0], offsets[0])
    data[: len(header)] = header
    return b"\0\0\0\1" + bytes(data)


if __name__ == "__main__":
    volume, output = sys.argv[1:]
    with open(output, "wb") as file:
        file.write(store(records(volume)))

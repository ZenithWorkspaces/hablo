#!/usr/bin/env python3
"""Draw Hablo's app icon. No font, no dependencies."""

import struct
import zlib
from pathlib import Path


def write_png(path: Path, width: int, height: int, pixels: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = b"".join(b"\x00" + pixels[y * width * 4:(y + 1) * width * 4] for y in range(height))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def blend(destination, source, alpha):
    inverse = 1 - alpha
    return tuple(int(destination[index] * inverse + source[index] * alpha) for index in range(3)) + (255,)


def main() -> None:
    size = 1024
    pixels = bytearray(size * size * 4)
    paper = (246, 241, 232)
    green = (62, 92, 74)
    clay = (176, 122, 84)
    for y in range(size):
        for x in range(size):
            # Rounded square.
            inset = 96
            radius = 210
            left, top = inset, inset
            right, bottom = size - inset, size - inset
            nx, ny = x, y
            if x < left + radius and y < top + radius:
                nx, ny = left + radius, top + radius
            elif x > right - radius and y < top + radius:
                nx, ny = right - radius, top + radius
            elif x < left + radius and y > bottom - radius:
                nx, ny = left + radius, bottom - radius
            elif x > right - radius and y > bottom - radius:
                nx, ny = right - radius, bottom - radius
            inside = (x - nx) ** 2 + (y - ny) ** 2 <= radius ** 2 and left <= x <= right and top <= y <= bottom
            color = green if inside else paper
            # Soft circle, like a quiet speech mark.
            dx, dy = x - 512, y - 500
            circle = dx * dx + dy * dy
            if inside and circle < 250 ** 2:
                edge = max(0, min(1, (250 - (circle ** 0.5)) / 2))
                color = blend(color, paper, edge)[:3]
            if inside and (x - 620) ** 2 + (y - 640) ** 2 < 70 ** 2:
                edge = max(0, min(1, (70 - (((x - 620) ** 2 + (y - 640) ** 2) ** 0.5)) / 2))
                color = blend(color, clay, edge)[:3]
            offset = (y * size + x) * 4
            pixels[offset:offset + 4] = bytes(color) + b"\xff"
    destination = Path(__file__).resolve().parents[1] / "Hablo" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
    write_png(destination, size, size, bytes(pixels))
    print(f"Wrote {destination}")


if __name__ == "__main__":
    main()

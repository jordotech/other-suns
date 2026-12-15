"""Draws the placeholder app icon in Midnight Neon: a pink star in a purple glow, and a turquoise planet on its orbit.

Run from anywhere: python3 tools/make-icon.py
The PNG has no alpha channel, because App Store Connect rejects an app icon with one.
"""
import math
from pathlib import Path
import struct
import zlib

SIZE = 1024
VOID, PINK, TURQUOISE, PURPLE, ORBIT = (0x0E, 0x0A, 0x1F), (0xFF, 0x2E, 0x93), (0x19, 0xE3, 0xD0), (0x8B, 0x5C, 0xF6), (0x4A, 0x3A, 0x8C)
OUT = Path(__file__).resolve().parents[1] / 'OtherSuns/Assets.xcassets/AppIcon.appiconset/AppIcon.png'


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def cover(edge):
    """Anti-aliased coverage of a shape whose boundary is `edge` pixels away, positive inside."""
    return min(1.0, max(0.0, edge + 0.5))


centre, orbit = SIZE / 2, 330
planet = (centre + orbit * math.cos(math.radians(-35)), centre + orbit * math.sin(math.radians(-35)))
rows = []
for y in range(SIZE):
    row = bytearray([0])  # PNG filter type: none
    for x in range(SIZE):
        d = math.hypot(x + 0.5 - centre, y + 0.5 - centre)
        colour = mix(VOID, PURPLE, 0.55 * math.exp(-(d / 260) ** 2))
        colour = mix(colour, ORBIT, cover(6 - abs(d - orbit)))
        colour = mix(colour, PINK, cover(150 - d))
        colour = mix(colour, TURQUOISE, cover(56 - math.hypot(x + 0.5 - planet[0], y + 0.5 - planet[1])))
        row += bytes(round(v) for v in colour)
    rows.append(bytes(row))

assert rows[0][1:4] == bytes(VOID) and rows[SIZE // 2][1 + 3 * SIZE // 2:4 + 3 * SIZE // 2] == bytes(PINK)


def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))


# Colour type 2 is 8-bit RGB: opaque by construction.
OUT.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', SIZE, SIZE, 8, 2, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(b''.join(rows), 9)) + chunk(b'IEND', b''))
print(f'Wrote {OUT}')

"""Draws the pixel-art app icon: a twin-tailed gamer girl with headphones."""
import struct
import zlib
from pathlib import Path

from scale2x import scale2x

# Left half of a 32 x 32 face; the right half is its mirror image.
HALF = """
................
................
.........KKKKKKK
.......KKPPPPPPP
......KPPKKKKKKK
.....KPPKLLLLLLL
.....KPKLLLLLLLL
....KPPKLLLLLLLL
..KKKPKLLLLLLLLL
.KPPKPPLLLLLLSLL
KPPPPPKLLLSLSSSS
KPPPPPKLSSSSSSSS
KPPPPPKLSKKKSSSS
.KPPPKKLSWEKSSSS
.KLKKLKLSEEKSSSS
KLLLLLKKSEEKSSSS
KLLLLKLKBBSSSSSS
KLLLKLLKSSSSSSSM
.KLLKLLKKSSSSSSS
.KLLKLK.KKSSSSSS
..KLKK....KKKKKK
...K......KHHHWW
.........KHHHHHW
........KSKHHHHH
........KSKHHHHH
.........KKHHHHH
..........KKKKKK
................
................
................
................
................
""".split()

COLOURS = {"K": "3d2352", "P": "f56cb4", "L": "bfa2ff", "S": "ffdfcc", "W": "fffdf8",
           "E": "7a3fa8", "B": "ff9fc2", "M": "d94a8c", "H": "ffa6d5"}


def rgba(hex_colour):
    return bytes.fromhex(hex_colour) + b"\xff"


def write_png(path, size, pixel):
    raw = b"".join(b"\x00" + b"".join(pixel(x, y) for x in range(size)) for y in range(size))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


assert len(HALF) == 32 and all(len(row) == 16 for row in HALF)
ART = scale2x([row + row[::-1] for row in HALF])  # 64 x 64


def art(size, scale, background):
    """The face centred on a square of `size`, each art pixel `scale` wide."""
    margin = (size - 64 * scale) // 2

    def pixel(x, y):
        ax, ay = (x - margin) // scale, (y - margin + 4 * scale) // scale
        if 0 <= ax < 64 and 0 <= ay < 64 and ART[ay][ax] != ".":
            return rgba(COLOURS[ART[ay][ax]])
        return background(x, y)
    return pixel


def sky(cell):
    return lambda x, y: rgba("d9bfff" if (x // cell + y // cell) % 2 == 0 else "e8ccff")


def clear(x, y):
    return b"\x00\x00\x00\x00"


root = Path(__file__).resolve().parent.parent
(root / "icons").mkdir(exist_ok=True)
write_png(root / "icons/icon.png", 512, art(512, 7, sky(64)))
write_png(root / "icons/android_main.png", 192, art(192, 3, sky(24)))
# Adaptive icons get cropped to a circle, so the face stays in the middle two thirds.
write_png(root / "icons/android_foreground.png", 432, art(432, 4, clear))
write_png(root / "icons/android_background.png", 432, sky(54))

"""Bakes the game's fixed colour palette: shaders/palette.png and shaders/palette_lut.png.

Change COLOURS, then run: python3 tools/make_palette.py (needs numpy and Pillow).

palette.png holds the colours in a row. palette_lut.png answers "what should this
colour become?" for a 32 x 32 x 32 grid of colours (red across, green down, one square
per blue level): its red and green channels are the places in the palette of two colours,
and blue is how much of the second to dither into the first. Working that out here means
the shader only has to look it up.
"""
from pathlib import Path

import numpy as np
from PIL import Image

COLOURS = [
    # Night sky, outlines and the night island
    "1a1040", "2b1a4d", "36205a", "402567", "6b53b5", "7f66c0",
    # Day sky and the day island
    "cdb6fd", "e4c0f6", "f4cdea", "ecb4f6", "dda4f0",
    # Sunset sky, the sunset island and the island's sides
    "9168c4", "b077c1", "cc78b5", "dc8cbf", "7c3f86",
    # Pinks
    "ffa6d5", "f056a0", "ff6f91", "8b3a6a",
    # Greens and blues
    "93d4c6", "5aa0a4", "34567f", "8ecbfa", "4a68c0",
    # Greys, for things in shade
    "8f93bd", "937d9c",
    # Warm and light
    "ffe083", "ffae6a", "b87058", "ffdfc4", "fffdf8",
]
LEVELS = 32
# How much further apart in colour a dithered pair may be. Higher gives flatter areas,
# lower gives smoother fades and more speckle.
SPECKLE_COST = 0.3
HUE_COST = 1.4  # how much worse a pair of different hues is than a light and dark pair

FOLDER = Path(__file__).parent.parent / "shaders"


def oklab(rgb):
    """Colours in a space where distance matches how different they look."""
    c = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    lms = np.cbrt(c @ np.array([
        [0.4122214708, 0.2119034982, 0.0883024619],
        [0.5363325363, 0.6806995451, 0.2817188376],
        [0.0514459929, 0.1073969566, 0.6299787005]]))
    return lms @ np.array([
        [0.2104542553, 1.9779984951, 0.0259040371],
        [0.7936177850, -2.4285922050, 0.7827717662],
        [-0.0040720468, 0.4505937099, -0.8086757660]])


def main():
    assert len(COLOURS) == len(set(COLOURS)) <= 32
    palette = np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in COLOURS], dtype=np.uint8)
    Image.fromarray(palette[None]).save(FOLDER / "palette.png")

    lab = oklab(palette / 255.0)
    step = np.arange(LEVELS) / (LEVELS - 1)
    blue, green, red = np.meshgrid(step, step, step, indexing="ij")
    want = oklab(np.stack([red, green, blue], -1).reshape(-1, 3))

    best = np.full(len(want), np.inf)
    out = np.zeros((len(want), 3), dtype=np.uint8)
    for a in range(len(lab)):
        for b in range(len(lab)):
            line = lab[b] - lab[a]
            length = line @ line
            # Up to half of b in a: the other half is the same pair the other way round.
            share = np.clip((want - lab[a]) @ line / length, 0.0, 0.5) if a != b else np.zeros(len(want))
            share = np.round(share * 16.0) / 16.0
            share[share < 0.1] = 0.0  # no lone specks on flat ground
            miss = np.linalg.norm(want - lab[a] - share[:, None] * line, axis=1)
            cost = miss + SPECKLE_COST * np.linalg.norm(line * [1.0, HUE_COST, HUE_COST]) * np.sqrt(share)
            better = cost < best
            best[better] = cost[better]
            out[better] = np.stack([np.full(len(want), a), np.full(len(want), b), np.round(share * 255.0)], -1)[better]
    # Blue squares side by side: x = blue * 32 + red, y = green.
    grid = out.reshape(LEVELS, LEVELS, LEVELS, 3).transpose(1, 0, 2, 3).reshape(LEVELS, LEVELS * LEVELS, 3)
    Image.fromarray(grid).save(FOLDER / "palette_lut.png")
    print("%d colours, worst miss %.3f" % (len(COLOURS), best.max()))


main()

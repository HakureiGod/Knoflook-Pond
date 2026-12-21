"""Builds client/assets/art/ground/ground_tiles.png, the ground tile atlas, from the Knoflook Idle
tiles in client/assets/art/knoflook_idle/ (16x16 tiles with a 1-pixel gap, as in Knoflook Idle).

The atlas is a row of 68x68 blocks, one per ground kind (GroundPaint.Kind), each laid out like
Knoflook Idle's sheets: a 3x3 patch sheet (edges and middle) in tiles (0..2, 0..2) and its four
inside corners (top-left, top-right, bottom-right, bottom-left) in row 3. Block 0 (thick grass)
holds just the grass tile, block 7 the 3x3 decoration sheet (flowers, pebbles, tufts).
Sand, rock, snow and lake bed are the dirt patch with the dirt colour swapped; the grass tufts
round the edges stay. Run: python tools/make_ground_tiles.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "client" / "assets" / "art" / "knoflook_idle"
OUT = ROOT / "client" / "assets" / "art" / "ground" / "ground_tiles.png"
BLOCK = 68
DIRT = (0xBB, 0x75, 0x47)
# Kind -> the colour that replaces the dirt (None: not a recolour).
RECOLOURS = {
    3: (0xD9, 0xB8, 0x80),  # sand
    4: (0x8B, 0x93, 0xAF),  # rock (Knoflook Idle's rock grey-blue)
    5: (0xE6, 0xEC, 0xF5),  # snow
    6: (0x3E, 0x5E, 0x58),  # lake bed (seen through the water)
}


def load(name: str) -> Image.Image:
    return Image.open(SRC / f"{name}.png").convert("RGBA")


def patch_block(sheet: Image.Image, corners: Image.Image, corner_row: int) -> Image.Image:
    block = Image.new("RGBA", (BLOCK, BLOCK), (0, 0, 0, 0))
    block.paste(sheet, (0, 0))
    block.paste(corners.crop((0, corner_row * 17, 67, corner_row * 17 + 16)), (0, 3 * 17))
    return block


def recolour(block: Image.Image, colour: tuple) -> Image.Image:
    out = block.copy()
    pixels = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = pixels[x, y]
            if a and (r, g, b) == DIRT:
                pixels[x, y] = (*colour, 255)
    return out


def main() -> None:
    corners = load("groundCorners")
    atlas = Image.new("RGBA", (BLOCK * 8, BLOCK), (0, 0, 0, 0))
    grass = Image.new("RGBA", (BLOCK, BLOCK), (0, 0, 0, 0))
    grass.paste(load("grassThick"), (0, 0))
    atlas.paste(grass, (0, 0))
    atlas.paste(patch_block(load("grassPath"), corners, 0), (BLOCK * 1, 0))
    dirt = patch_block(load("farmGround"), corners, 1)
    atlas.paste(dirt, (BLOCK * 2, 0))
    for kind, colour in RECOLOURS.items():
        atlas.paste(recolour(dirt, colour), (BLOCK * kind, 0))
    decor = Image.new("RGBA", (BLOCK, BLOCK), (0, 0, 0, 0))
    decor.paste(load("grassDecor"), (0, 0))
    atlas.paste(decor, (BLOCK * 7, 0))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT)
    print(f"Wrote {OUT.relative_to(ROOT)} ({atlas.width}x{atlas.height})")


if __name__ == "__main__":
    main()

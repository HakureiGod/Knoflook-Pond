"""Builds the detail textures in client/assets/art/detail/: small grey pixel textures that tint an
object's own colour (white = the colour as set, darker greys = darker tones of it), in the flat
Knoflook Idle style. 32x32 pixels = 1 metre on an object.

- planks.png: boards with dark gaps, a lighter and darker board here and there, joints and nails
  (like Knoflook Idle's pier: main, darker board, gap)
- wood.png: wood grain for posts, frames and signs
- bark.png: ridged bark for tree trunks and logs
- stone.png: rock with blotches and cracks
- leaves.png: clumps of leaves with darker undersides (like Knoflook Idle's oak crown)

Run: python tools/make_detail_textures.py (the patterns are fixed: the same every time).
"""
import random
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "client" / "assets" / "art" / "detail"
SIZE = 32
MAIN, DARK, DARKER, GAP = 255, 222, 196, 140  # grey tones (1.0, ~0.87, ~0.77, ~0.55)


def save(name: str, pixels: list) -> None:
    image = Image.new("RGB", (SIZE, SIZE))
    image.putdata([(v, v, v) for row in pixels for v in row])
    image.save(OUT / f"{name}.png")


def planks() -> list:
    rng = random.Random(3)
    px = [[MAIN] * SIZE for _ in range(SIZE)]
    for board in range(4):
        top = board * 8
        tone = rng.choice([MAIN, MAIN, DARK])
        joint = rng.randrange(4, 28)
        for y in range(top, top + 8):
            for x in range(SIZE):
                px[y][x] = GAP if y == top + 7 else tone
            px[y][joint] = GAP if y != top + 7 else GAP
        for y in (top + 2, top + 4):  # nails beside the joint
            px[y][(joint + 2) % SIZE] = DARKER
            px[y][(joint - 2) % SIZE] = DARKER
        for _ in range(3):  # a little grain
            gx, gy = rng.randrange(SIZE), rng.randrange(top + 1, top + 6)
            for x in range(gx, gx + rng.randrange(3, 7)):
                px[gy][x % SIZE] = DARK if tone == MAIN else DARKER
    return px


def wood() -> list:
    rng = random.Random(5)
    px = [[MAIN] * SIZE for _ in range(SIZE)]
    for x in range(0, SIZE, 4):
        start = rng.randrange(SIZE)
        for i in range(rng.randrange(10, 26)):
            px[(start + i) % SIZE][(x + rng.choice([0, 0, 1])) % SIZE] = DARK
    cx, cy = 20, 12  # a knot
    for dx, dy in [(0, 0), (1, 0), (0, 1), (1, 1)]:
        px[cy + dy][cx + dx] = DARKER
    for dx, dy in [(-1, 0), (2, 0), (0, -1), (1, -1), (0, 2), (1, 2)]:
        px[cy + dy][cx + dx] = DARK
    return px


def bark() -> list:
    rng = random.Random(9)
    px = [[MAIN] * SIZE for _ in range(SIZE)]
    for x in range(SIZE):
        if x % 4 == 3:
            for y in range(SIZE):
                px[y][x] = DARKER
        elif x % 4 == 2:
            for y in range(SIZE):
                px[y][x] = DARK
    for _ in range(10):  # breaks across the ridges
        x, y = rng.randrange(SIZE), rng.randrange(SIZE)
        for i in range(rng.randrange(2, 4)):
            px[y][(x + i) % SIZE] = GAP
    return px


def stone() -> list:
    rng = random.Random(13)
    px = [[MAIN] * SIZE for _ in range(SIZE)]
    for _ in range(7):  # darker blotches
        cx, cy, r = rng.randrange(SIZE), rng.randrange(SIZE), rng.randrange(3, 6)
        for y in range(-r, r + 1):
            for x in range(-r, r + 1):
                if x * x + y * y <= r * r - rng.randrange(0, 3):
                    px[(cy + y) % SIZE][(cx + x) % SIZE] = DARK
    for _ in range(4):  # cracks
        x, y = rng.randrange(SIZE), rng.randrange(SIZE)
        for _ in range(rng.randrange(5, 10)):
            px[y % SIZE][x % SIZE] = GAP
            x += rng.choice([1, 1, 0])
            y += rng.choice([1, 0, -1])
    return px


def leaves() -> list:
    rng = random.Random(21)
    px = [[MAIN] * SIZE for _ in range(SIZE)]
    # Rows of rounded clumps; each clump's lower edge is a darker crescent (its shadow).
    for row, y0 in enumerate(range(2, SIZE, 8)):
        for x0 in range(-4 + (row % 2) * 5, SIZE, 10):
            cx, cy = x0 + rng.randrange(0, 3), y0 + rng.randrange(0, 2)
            for dx in range(-4, 5):
                for dy in (2, 3):
                    if dx * dx + dy * dy * 2 <= 20:
                        px[(cy + dy) % SIZE][(cx + dx) % SIZE] = DARK if dy == 2 else DARKER
    return px


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in [("planks", planks), ("wood", wood), ("bark", bark), ("stone", stone), ("leaves", leaves)]:
        save(name, make())
    print(f"Wrote planks, wood, bark, stone and leaves to {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()

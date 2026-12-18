"""Prepara las imágenes del sobre para la apertura de sobres.

Uso: python tool/prepare_pack_assets.py <SobreClashOfWords.jpg>

Quita el fondo gris claro con un relleno desde los bordes, recorta al sobre y
lo parte en la tira sellada de arriba (pack-top.png) y el resto
(pack-body.png). También guarda el sobre entero (pack.png).
"""
import sys
from collections import deque
from pathlib import Path

from PIL import Image

STRIP_ROWS = 120  # filas de la tira, sobre el recorte original (~1216 de ancho)
TARGET_WIDTH = 600


def is_background(r, g, b):
    return r > 200 and g > 200 and b > 200 and max(r, g, b) - min(r, g, b) < 25


def main(path):
    image = Image.open(path).convert("RGBA")
    width, height = image.size
    pixels = image.load()
    seen = bytearray(width * height)
    queue = deque()
    for x in range(width):
        queue.extend([(x, 0), (x, height - 1)])
    for y in range(height):
        queue.extend([(0, y), (width - 1, y)])
    while queue:
        x, y = queue.popleft()
        if x < 0 or y < 0 or x >= width or y >= height or seen[y * width + x]:
            continue
        r, g, b, _ = pixels[x, y]
        if not is_background(r, g, b):
            continue
        seen[y * width + x] = 1
        pixels[x, y] = (r, g, b, 0)
        queue.extend([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
    bbox = image.getchannel("A").getbbox()
    pack = image.crop(bbox)
    print("recorte:", pack.size)
    scale = TARGET_WIDTH / pack.width
    pack = pack.resize((TARGET_WIDTH, round(pack.height * scale)), Image.LANCZOS)
    strip = round(STRIP_ROWS * scale)
    out = Path(__file__).resolve().parent.parent / "assets" / "packs"
    out.mkdir(parents=True, exist_ok=True)
    pack.save(out / "pack.png", optimize=True)
    pack.crop((0, 0, pack.width, strip)).save(out / "pack-top.png", optimize=True)
    pack.crop((0, strip, pack.width, pack.height)).save(
        out / "pack-body.png", optimize=True
    )
    print("final:", pack.size, "tira:", strip)


if __name__ == "__main__":
    main(sys.argv[1])

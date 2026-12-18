"""Separa el cuerpo del sobre en capas para el paralaje de la apertura.

Uso: python tool/split_pack_layers.py

Lee assets/packs/pack-body.png (lo deja tool/prepare_pack_assets.py) y escribe:
  pack-base.png     el foil teal con sellos y filete dorado, sin el arte
  pack-logo.png     libro, espada, estallido, título y hojas
  pack-sparkles.png los destellos celestes de cuatro puntas
Necesita numpy y opencv-python.
"""
from pathlib import Path

import cv2
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "assets" / "packs"


def main():
    rgba = cv2.imread(str(OUT / "pack-body.png"), cv2.IMREAD_UNCHANGED)
    bgr = rgba[:, :, :3]
    alpha = rgba[:, :, 3]
    height, width = alpha.shape
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV_FULL).astype(np.float32)
    hue = hsv[:, :, 0] / 255 * 360
    sat = hsv[:, :, 1] / 255
    val = hsv[:, :, 2] / 255

    # Arte = lo que no es el foil teal: otro tono, muy claro o muy oscuro
    # (los contornos negros). Solo dentro del filete dorado.
    teal = (hue > 168) & (hue < 208) & (sat > 0.25) & (val > 0.16) & (val < 0.72)
    art = ~teal
    inner = np.zeros((height, width), bool)
    mx = int(width * 0.115)
    top, bottom = int(height * 0.088), int(height * 0.115)
    inner[top : height - bottom, mx : width - mx] = True
    art &= inner & (alpha > 0)
    art = cv2.morphologyEx(art.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3)))
    art = cv2.dilate(art, np.ones((5, 5), np.uint8))

    # Los destellos: componentes chicos, celestes y claros.
    count, labels, stats, _ = cv2.connectedComponentsWithStats(art, connectivity=8)
    sparkles = np.zeros_like(art)
    for i in range(1, count):
        x, y, w, h, area = stats[i]
        if max(w, h) > 90 or area < 30:
            continue
        mask = labels == i
        mean_hue = float(hue[mask].mean())
        mean_val = float(val[mask].mean())
        if 165 < mean_hue < 205 and mean_val > 0.6:
            sparkles[mask] = 1
    logo = art.copy()
    logo[sparkles == 1] = 0

    # Base: se borra el arte y se rellena con el teal de alrededor.
    base = cv2.inpaint(bgr, art * 255, 9, cv2.INPAINT_TELEA)
    # Se suaviza solo lo rellenado para que no queden manchas.
    soft = cv2.GaussianBlur(base, (0, 0), 20)
    mask3 = np.clip(
        cv2.GaussianBlur(art.astype(np.float32), (0, 0), 6) * 1.6, 0, 1
    )[:, :, None]
    base = (base * (1 - mask3) + soft * mask3).astype(np.uint8)
    cv2.imwrite(str(OUT / "pack-base.png"), np.dstack([base, alpha]))

    def layer(mask, name):
        soft_alpha = cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 0.8)
        soft_alpha = np.clip(soft_alpha * 1.15, 0, 1)
        out = np.dstack([bgr, (soft_alpha * alpha).astype(np.uint8)])
        cv2.imwrite(str(OUT / name), out)

    layer(logo, "pack-logo.png")
    layer(sparkles, "pack-sparkles.png")
    print("listo:", width, "x", height, "- destellos:", int(sparkles.sum()))


if __name__ == "__main__":
    main()

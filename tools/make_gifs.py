"""Arma los GIF de la documentación a partir de los cuadros PNG que graba tools/grabar_gifs.ps1.

    python tools/make_gifs.py <carpeta_con_cuadros> <carpeta_destino>

Cada subcarpeta (intro, bucle, ...) se convierte en <destino>/<nombre>.gif a 480 px de ancho y 10 fps.
Necesita Pillow (pip install pillow).
"""
import sys
from pathlib import Path

from PIL import Image

WIDTH = 480
STEP = 2            # de 20 fps grabados, uno de cada 2 → 10 fps
# Recorte por clip (en cuadros grabados a 20 fps): saltar el principio que no aporta.
SKIP = {"intro": 140, "bucle": 8, "arbol": 10, "maquinas": 10, "montana_baja": 10}
MAX_FRAMES = 100    # tope de cuadros del GIF (10 s) para que no pese demasiado


def build(src: Path, dst: Path) -> None:
    frames = sorted(src.glob("f*.png"))
    frames = frames[SKIP.get(src.name, 0)::STEP][:MAX_FRAMES]
    if not frames:
        print(f"{src.name}: sin cuadros")
        return
    imgs = []
    for f in frames:
        im = Image.open(f).convert("RGB")
        h = round(im.height * WIDTH / im.width)
        im = im.resize((WIDTH, h), Image.LANCZOS)
        imgs.append(im.quantize(colors=96, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    out = dst / f"{src.name}.gif"
    imgs[0].save(out, save_all=True, append_images=imgs[1:], duration=1000 // (20 // STEP), loop=0, optimize=True)
    print(f"{src.name}: {len(imgs)} cuadros, {out.stat().st_size / 1e6:.1f} MB")


def main() -> None:
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    dst.mkdir(parents=True, exist_ok=True)
    for d in sorted(p for p in src.iterdir() if p.is_dir()):
        build(d, dst)


if __name__ == "__main__":
    main()

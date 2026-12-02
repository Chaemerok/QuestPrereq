"""Convierte art/icon-source.png en los iconos del addon (TGA 32 bits con alfa, lo que lee el juego):

  QuestPrereq/Media/icon.tga        64x64 cuadrado (lista de addons, ## IconTexture)
  QuestPrereq/Media/icon-round.tga  64x64 recortado en círculo (botón del minimapa, que es redondo)

Uso: python scripts/convert-icon.py [ruta de la imagen]   (requiere Pillow)
"""
import os
import sys
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SIZE = 64
CROP = 0.04   # recorte de cada borde (el dibujo deja margen de fondo)

src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "art", "icon-source.png")
im = Image.open(src).convert("RGBA")
w, h = im.size
side = min(w, h)
im = im.crop(((w - side) // 2, (h - side) // 2, (w + side) // 2, (h + side) // 2))
m = int(side * CROP)
im = im.crop((m, m, side - m, side - m))

media = os.path.join(ROOT, "QuestPrereq", "Media")
square = im.resize((SIZE, SIZE), Image.LANCZOS)
square.save(os.path.join(media, "icon.tga"))

# círculo con borde suavizado: máscara a 4x y reducida
big = SIZE * 4
mask = Image.new("L", (big, big), 0)
ImageDraw.Draw(mask).ellipse([0, 0, big - 1, big - 1], fill=255)
mask = mask.resize((SIZE, SIZE), Image.LANCZOS)
round_ = square.copy()
round_.putalpha(mask)
round_.save(os.path.join(media, "icon-round.tga"))
print("ok:", os.path.join(media, "icon.tga"), os.path.join(media, "icon-round.tga"))

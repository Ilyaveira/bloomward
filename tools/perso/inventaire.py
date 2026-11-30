"""Planche d'inventaire des packs MakeHuman : une vignette par élément, avec son pack et son nom.

Usage : python3 -I tools/perso/inventaire.py $MH_PACKS sortie.jpg suits02 shirts01 pants01 ...
Sert à choisir les pièces de la voie A avant de promettre un habit. Les vignettes sont des fichiers téléchargés :
elles sont seulement lues comme images. Un élément qui reprend le costume d'un personnage existant est à écarter,
même si sa licence est CC0.
"""
import sys, os, glob
from PIL import Image, ImageDraw, ImageFont
root, out = sys.argv[1], sys.argv[2]
packs = sys.argv[3:]
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
items = []
for p in packs:
    for t in sorted(glob.glob(os.path.join(root, p, "x", "*", "*", "*.thumb"))):
        items.append((p, os.path.basename(os.path.dirname(t)), t))
C, W, H = 8, 190, 214
rows = (len(items) + C - 1) // C
sheet = Image.new("RGB", (C * W, rows * H), (250, 250, 250))
d = ImageDraw.Draw(sheet)
for k, (p, name, t) in enumerate(items):
    x, y = (k % C) * W, (k // C) * H
    try:
        im = Image.open(t).convert("RGBA").resize((180, 180))
        bg = Image.new("RGBA", im.size, (225, 228, 232, 255)); bg.alpha_composite(im)
        sheet.paste(bg.convert("RGB"), (x + 5, y + 2))
    except Exception as e:
        d.text((x + 5, y + 80), "illisible", font=font, fill=(200, 0, 0))
    d.text((x + 5, y + 184), "%d %s" % (k, p), font=font, fill=(120, 40, 40))
    d.text((x + 5, y + 198), name[:29], font=font, fill=(0, 0, 0))
sheet.save(out, quality=88)
print(out, sheet.size, len(items))
for k, (p, name, t) in enumerate(items):
    print(k, p, name)

"""Tire des textures d'origine des habits (packs MakeHuman, CC0) des cartes de détail en niveaux de gris :
rouge = relief local (128 = neutre : galons, coutures, mailles, lanières), vert = zone du gilet sur la tunique.
Les couleurs d'origine ne sont pas reprises : le jeu applique ses propres aplats, modulés par ces cartes.

Usage : python3 tools/perso/detail_maps.py /dossier/des/packs assets/models/mpfb
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

packs, out = sys.argv[1], sys.argv[2]
SRC = {"tunique": "suits02/x/clothes/rehmanpolanski_viking_tunic/TUNIC_Viking.png",
       "pantalon": "suits02/x/clothes/rehmanpolanski_viking_pants/PantsViking.png",
       "bottes": "suits02/x/clothes/rehmanpolanski_viking_boots/BootsViking.png"}

def blur(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), dtype=np.float32) / 255.0

for name, rel in SRC.items():
    rgb = np.asarray(Image.open(os.path.join(packs, rel)).convert("RGB").resize((1024, 1024), Image.LANCZOS), dtype=np.float32) / 255.0
    lum = rgb.mean(axis=2)
    inside = (lum < 0.93).astype(np.float32)                 # le fond des planches est blanc
    base = blur(lum * inside, 28) / np.maximum(blur(inside, 28), 0.02)
    detail = np.where(inside > 0, lum / np.maximum(base, 0.03), 1.0)
    detail = np.clip(0.5 + (detail - 1.0) * 0.5, 0.0, 1.0)   # 0,5 = neutre
    zone = np.zeros_like(lum)
    if name == "tunique":
        # le gilet : là où la texture d'origine porte un motif serré (mailles), au centre du torse
        var = np.sqrt(np.maximum(blur(lum * lum, 4) - blur(lum, 4) ** 2, 0.0))
        m = blur((var > 0.035).astype(np.float32), 7) > 0.42
        yy, xx = np.mgrid[0:1024, 0:1024] / 1024.0
        box = (yy > 0.15) & (yy < 0.47) & (((xx > 0.08) & (xx < 0.37)) | ((xx > 0.53) & (xx < 0.83)))
        zone = blur((m & box).astype(np.float32), 1.5)
    img = np.stack([detail, zone, np.zeros_like(lum)], axis=2)
    Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(out, "detail_%s.png" % name), optimize=True)
    print("WROTE detail_%s.png" % name, "gilet %.1f %%" % (100 * float((zone > 0.5).mean())))

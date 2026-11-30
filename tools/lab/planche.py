"""Planche de comparaison : plusieurs captures recadrées côte à côte, chacune avec son étiquette.

Usage : python3 tools/lab/planche.py sortie.jpg x0,y0,x1,y1 échelle image1.png "Avant" image2.png "Après" [...]
  ex. : python3 tools/lab/planche.py D12-face.jpg 590,110,1010,880 1.4 a.png "Avant (D11)" b.png "Après (D12)"
Cadres utiles en 1600x900 : en pied de face 590,110,1010,880 ; épaules (vue 6) 400,130,1200,900 ; dos (vue 2) 580,160,1020,720.
"""
import sys, glob
from PIL import Image, ImageDraw, ImageFont

out, box, scale = sys.argv[1], tuple(int(v) for v in sys.argv[2].split(",")), float(sys.argv[3])
pairs = list(zip(sys.argv[4::2], sys.argv[5::2]))
fonts = glob.glob("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf") or glob.glob("/usr/share/fonts/**/*Bold*.ttf", recursive=True)
font = ImageFont.truetype(fonts[0], 30) if fonts else ImageFont.load_default()
w, h = int((box[2] - box[0]) * scale), int((box[3] - box[1]) * scale)
board = Image.new("RGB", (w * len(pairs) + 12 * (len(pairs) - 1), h), (245, 242, 236))
for k, (path, text) in enumerate(pairs):
    im = Image.open(path).convert("RGB").crop(box).resize((w, h), Image.LANCZOS)
    d = ImageDraw.Draw(im, "RGBA")
    d.rounded_rectangle((16, 16, 44 + d.textlength(text, font=font), 66), 10, fill=(20, 24, 30, 170))
    d.text((30, 23), text, font=font, fill=(255, 255, 255, 255))
    board.paste(im, (k * (w + 12), 0))
board.save(out, quality=90)
print(out, board.size)

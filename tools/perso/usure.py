"""Carte d'usure d'un habit, peinte dans son dépliage (UV) à partir de la position de chaque point sur le corps
au repos : tissu élimé, zones du pantalon et des bottes (pour leur donner une autre teinte), lumières éteintes.

Appelé par build_mpfb.py quand une pièce de la fiche a une clé "usure". Écrit <fiche>_<clé>_usure.png :
  rouge = tissu élimé (0 intact, 1 très usé) ; vert = pantalon (0,6 : teinte seule, sous la ceinture) ; bleu = bottes ;
  vert et bleu ensemble = lumière éteinte (dans le pantalon et les bottes, elles le sont toutes).
Lu par lab/perso_detail.gdshader.

Repère : celui de Blender au repos (x = gauche du personnage en positif, y = dos en positif, z = hauteur, en mètres,
bras écartés). Clés de "usure" :
  "taille" (1024), "elime" (force, 1.0), "graine" (dessin de l'usure),
  "pantalon" : [bas, haut] hauteurs de l'ourlet et de la ceinture ; plus bas, ce sont les bottes,
  "eteintes" : {"part": part des lumières éteintes au-dessus de la ceinture (0 à 1), "graine": n,
                "allumees": [{"centre": [x, y, z], "rayon": r}]  (lumières gardées allumées quoi qu'il arrive)}
"""
import numpy as np


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise3(p, freq, seed):
    """Bruit lisse (0 à 1) dans l'espace : valeurs tirées au hasard sur une grille, fondues entre elles."""
    rng = np.random.default_rng(seed)
    n = 32
    grid = rng.random((n, n, n), dtype=np.float32)
    q = p * freq + 100.0
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)
    out = np.zeros(p.shape[:-1], np.float32)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out += w * grid[(i[..., 0] + dx) % n, (i[..., 1] + dy) % n, (i[..., 2] + dz) % n]
    return out


def raster(mesh, size):
    """Position et normale au repos de chaque point du dépliage (triangle par triangle)."""
    pos = np.zeros((size, size, 3), np.float32)
    nor = np.zeros((size, size, 3), np.float32)
    mask = np.zeros((size, size), bool)
    uvs = mesh.uv_layers.active.data
    co = np.array([v.co[:] for v in mesh.vertices], np.float32)
    no = np.array([v.normal[:] for v in mesh.vertices], np.float32)
    for poly in mesh.polygons:
        loops = list(poly.loop_indices)
        for k in range(1, len(loops) - 1):
            tri = (loops[0], loops[k], loops[k + 1])
            vi = [mesh.loops[l].vertex_index for l in tri]
            t = np.array([[uvs[l].uv[0] * size, (1.0 - uvs[l].uv[1]) * size] for l in tri], np.float32)
            x0, y0 = np.floor(t.min(0)).astype(int) - 1
            x1, y1 = np.ceil(t.max(0)).astype(int) + 1
            x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size), min(y1, size)
            if x1 <= x0 or y1 <= y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
            if abs(d) < 1e-9:
                continue
            a = ((t[1, 1] - t[2, 1]) * (gx - t[2, 0]) + (t[2, 0] - t[1, 0]) * (gy - t[2, 1])) / d
            b = ((t[2, 1] - t[0, 1]) * (gx - t[2, 0]) + (t[0, 0] - t[2, 0]) * (gy - t[2, 1])) / d
            c = 1.0 - a - b
            inside = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
            if not inside.any():
                continue
            w = np.stack([a, b, c], -1)[inside]
            ys, xs = np.nonzero(inside)
            pos[ys + y0, xs + x0] = w @ co[vi]
            nor[ys + y0, xs + x0] = w @ no[vi]
            mask[ys + y0, xs + x0] = True
    # les bords des îlots débordent un peu, pour que le filtrage de la texture ne ramène pas de vide
    for _ in range(6):
        for sh in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            m2 = np.roll(mask, sh, (0, 1)) & ~mask
            pos[m2] = np.roll(pos, sh, (0, 1))[m2]
            nor[m2] = np.roll(nor, sh, (0, 1))[m2]
            mask |= m2
    ln = np.linalg.norm(nor, axis=-1, keepdims=True)
    return pos, nor / np.maximum(ln, 1e-6), mask


def paint(pos, nor, mask, sp):
    x, z = pos[..., 0], pos[..., 2]
    seed = int(sp.get("graine", 7))
    legs = np.abs(x) < 0.30
    hem, belt = sp.get("pantalon", [0.15, 0.93])
    # pantalon : 1 sous la ceinture (teinte, et plus de lignes ni de lumières), 0,6 jusqu'au milieu de la ceinture
    # (teinte seule, pour ne laisser aucun liseré clair sous la ceinture sans toucher à sa boucle)
    trousers = np.where(z < belt - 0.07, 1.0, 0.6).astype(np.float32) * (legs & (z >= hem) & (z < belt + 0.025))
    boots = (legs & (z < hem)).astype(np.float32)
    # tissu élimé : genoux et devant des cuisses, bas des jambes près de l'ourlet, coudes, poignets ; dessin irrégulier
    n_lo = noise3(pos, 8.0, seed)
    n_hi = noise3(pos, 30.0, seed + 1)
    front = np.clip(-nor[..., 1], 0, 1)
    back = np.clip(nor[..., 1], 0, 1)
    knees = np.exp(-((z - 0.50) / 0.09) ** 2) * front * legs
    thighs = np.exp(-((z - 0.70) / 0.10) ** 2) * front * legs * 0.45
    seat = np.exp(-((z - 0.84) / 0.07) ** 2) * back * legs * 0.35
    hems = (1.0 - sstep(hem, hem + 0.09, z)) * trousers * 0.9
    elbows = np.exp(-((np.abs(x) - 0.33) / 0.05) ** 2) * back * (~legs) * 0.7
    cuffs = sstep(0.385, 0.43, np.abs(x)) * (~legs) * 0.5
    raw = (knees + thighs + seat + hems + elbows + cuffs) * (0.45 + 1.0 * n_lo)
    worn = sstep(0.20, 0.85, raw * (0.75 + 0.5 * n_hi)) * float(sp.get("elime", 1.0))
    dead = np.zeros_like(worn)
    et = sp.get("eteintes")
    if et:
        nd = noise3(pos, 5.0, int(et.get("graine", 3)))
        # rang du bruit : la part demandée des points est éteinte, quelle que soit la forme du bruit
        cut = np.quantile(nd[mask], 1.0 - float(et.get("part", 0.5)))
        dead = ((nd > cut) & (z >= belt)).astype(np.float32)
        for on in et.get("allumees", []):
            dead[np.linalg.norm(pos - np.array(on["centre"], np.float32), axis=-1) < on["rayon"]] = 0.0
    return np.stack([worn, np.maximum(trousers, dead), np.maximum(boots, dead)], -1) * mask[..., None]


def bake(obj, sp, path):
    import bpy
    size = int(sp.get("taille", 1024))
    pos, nor, mask = raster(obj.data, size)
    rgb = np.clip(paint(pos, nor, mask, sp), 0.0, 1.0)
    img = bpy.data.images.new("usure", size, size, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    px = np.ones((size, size, 4), np.float32)
    px[..., :3] = rgb[::-1]          # Blender range les lignes de bas en haut
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("USURE", path, "couvert %.0f %%" % (100.0 * mask.mean()), "élimé moy %.2f" % float(rgb[..., 0][mask].mean()))

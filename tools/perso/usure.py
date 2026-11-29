"""Carte d'usure d'un habit : taches de terre, pièces cousues, reprises et lumières éteintes, peintes dans le
dépliage (UV) de l'habit à partir de la position de chaque point sur le corps au repos.

Appelé par build_mpfb.py quand une pièce de la fiche a une clé "usure". Écrit <fiche>_<clé>_usure.png :
  rouge = terre (0 propre, 1 très taché) ; vert = pièce cousue ; bleu = fil de couture (points autour des
  pièces, reprises) ; vert et bleu ensemble = lumière éteinte. Lu par lab/perso_detail.gdshader.

Repère : celui de Blender au repos (x = gauche du personnage en positif, y = dos en positif, z = hauteur, en mètres,
bras écartés). Clés de "usure" :
  "taille" (1024), "terre" (force, 1.0), "graine" (dessin des taches),
  "pieces" : [{"centre": [x, y, z], "normale": [x, y, z], "demi": [demi-largeur, demi-hauteur], "angle": degrés}],
  "reprises" : [{"centre": [x, y, z], "normale": [x, y, z], "longueur": m, "angle": degrés}]  (déchirure recousue),
  "eteintes" : {"sous": hauteur sous laquelle tout est éteint, "part": part éteinte au-dessus (0 à 1), "graine": n,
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


def frame(normal, angle):
    """Repère posé sur le corps : deux directions le long de la surface (en travers, vers le haut) et la normale."""
    n = np.array(normal, np.float32); n /= np.linalg.norm(n)
    side = np.cross(np.array([0, 0, 1], np.float32), n); side /= np.linalg.norm(side)
    up = np.cross(n, side)
    ang = np.radians(angle)
    return side * np.cos(ang) + up * np.sin(ang), up * np.cos(ang) - side * np.sin(ang), n


def paint(pos, nor, mask, sp):
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    seed = int(sp.get("graine", 7))
    legs = np.abs(x) < 0.30
    # terre : bas des jambes, genoux (devant), coudes et poignets ; dessin irrégulier
    n_lo = noise3(pos, 9.0, seed)
    n_hi = noise3(pos, 34.0, seed + 1)
    low = (1.0 - sstep(0.04, 0.42, z)) * 1.0
    knees = np.exp(-((z - 0.52) / 0.075) ** 2) * np.clip(-nor[..., 1], 0, 1) * legs * 1.2
    elbows = np.exp(-((np.abs(x) - 0.33) / 0.05) ** 2) * np.clip(nor[..., 1], 0, 1) * (~legs) * 0.7
    cuffs = sstep(0.385, 0.43, np.abs(x)) * (~legs) * 0.6
    raw = (low + knees + elbows + cuffs) * (0.35 + 1.1 * n_lo)
    dirt = sstep(0.18, 0.80, raw * (0.75 + 0.5 * n_hi)) * 0.8 * float(sp.get("terre", 1.0))
    patch = np.zeros_like(dirt)
    thread = np.zeros_like(dirt)
    for pc in sp.get("pieces", []):
        c = np.array(pc["centre"], np.float32)
        side, up, n = frame(pc["normale"], pc.get("angle", 0.0))
        d = pos - c
        u = (d @ side) / pc["demi"][0]
        v = (d @ up) / pc["demi"][1]
        # carré aux coins arrondis, un peu de travers ; seulement du côté du corps où la pièce est cousue
        near = (np.abs(d @ n) < 0.07) & ((nor @ n) > 0.15)
        k = (np.abs(u) ** 4 + np.abs(v) ** 4) ** 0.25 + 0.05 * (noise3(pos, 40.0, seed + 5) - 0.5)
        patch = np.maximum(patch, (1.0 - sstep(0.97, 1.03, k)) * near)
        # points de couture : des tirets le long du bord de la pièce, à l'intérieur
        along = np.where(np.abs(u) > np.abs(v), v * pc["demi"][1], u * pc["demi"][0])
        dash = np.modf(np.abs(along) / 0.018)[0] < 0.6
        edge = (1.0 - k) * min(pc["demi"])          # distance au bord, en mètres
        ring = (edge > 0.006) & (edge < 0.012)
        thread = np.maximum(thread, (ring & dash & near).astype(np.float32))
    for rp in sp.get("reprises", []):
        side, up, n = frame(rp["normale"], rp.get("angle", 0.0))
        d = pos - np.array(rp["centre"], np.float32)
        u, v = d @ side, d @ up
        near = (np.abs(d @ n) < 0.07) & ((nor @ n) > 0.15) & (np.abs(u) < rp["longueur"] * 0.5)
        # une ligne recousue, avec de petits points en travers tous les 14 mm
        cross = (np.modf(np.abs(u + 10.0) / 0.014)[0] < 0.40) & (np.abs(v) < 0.012)
        thread = np.maximum(thread, ((cross | (np.abs(v) < 0.003)) & near).astype(np.float32))
    dead = np.zeros_like(dirt)
    et = sp.get("eteintes")
    if et:
        nd = noise3(pos, 5.0, int(et.get("graine", 3)))
        # rang du bruit : la part demandée des points est éteinte, quelle que soit la forme du bruit
        cut = np.quantile(nd[mask], 1.0 - float(et.get("part", 0.5)))
        dead = ((nd > cut) | (z < float(et.get("sous", 0.0)))).astype(np.float32)
        for on in et.get("allumees", []):
            dead[np.linalg.norm(pos - np.array(on["centre"], np.float32), axis=-1) < on["rayon"]] = 0.0
    g = np.maximum(patch * (1.0 - thread), dead)
    b = np.maximum(thread, dead)
    # une lumière éteinte ne se confond pas avec une pièce ou un fil : là où il y a une pièce, la pièce gagne
    both = dead > 0.5
    g = np.where(both & (patch > 0.5), patch * (1.0 - thread), g)
    b = np.where(both & (patch > 0.5), thread, b)
    return np.stack([dirt * (1.0 - patch * 0.6), g, b], -1) * mask[..., None]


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
    print("USURE", path, "couvert %.0f %%" % (100.0 * mask.mean()), "terre moy %.2f" % float(rgb[..., 0][mask].mean()))

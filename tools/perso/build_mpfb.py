"""Génère le personnage modelé de Bloomward avec MPFB (MakeHuman pour Blender, éléments de base CC0),
l'habille à partir des volumes d'aide du maillage de base (collant, jupe, yeux), lui fait des cheveux
et des sourcils, puis l'exporte en GLB avec son squelette « game_engine ».

Usage (Blender en module Python `bpy`, MPFB 2.0.18 cloné depuis github.com/makehumancommunity/mpfb2) :
    MPFB_SRC=/chemin/vers/mpfb2/src/mpfb python -I tools/perso/build_mpfb.py -- assets/models/mpfb/perso_mpfb.glb

Avec MH_PACKS=/dossier/des/packs (packs CC0 « suits02 » et « hair01 » de MakeHuman, décompressés chacun dans
<pack>/x/), les habits et les cheveux viennent de ces packs au lieu d'être fabriqués :
tunique, pantalon et bottes de RehmanPolanski, cheveux de culturalibre (tous CC0).

Avec FICHE=assets/models/mpfb/<nom>.json (et MH_PACKS), le personnage vient d'une fiche : "corps" (réglages
de morphologie), "visage" (cibles MPFB), "pieces" (éléments des packs : clé, pack, nom, type, "gonfler",
"ample" pour donner une coupe droite à un pantalon, "usure" pour peindre la carte d'usure, voir tools/perso/usure.py),
"peau_au_dessus" (hauteur sous laquelle la peau cachée par les habits est retirée). La même fiche donne au
labo les couleurs, les cartes de zones et les pièces faites par code (lab/perso_modele.gd).
"""
import bpy, bmesh, sys, os, json, glob
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common
out = sys.argv[sys.argv.index("--") + 1]
PACKS = os.environ.get("MH_PACKS")
# Fiche du personnage (JSON) : corps, visage, pièces des packs. Sans fiche, on fabrique le premier personnage (médiéval).
FICHE = json.load(open(os.environ["FICHE"], encoding="utf-8")) if os.environ.get("FICHE") else None
if FICHE and not PACKS:
    raise SystemExit("Une fiche demande MH_PACKS (dossier des packs MakeHuman).")
bpy.ops.wm.read_factory_settings(use_empty=True)
common.boot()
HumanService = common.dyn("mpfb.services.humanservice", "HumanService")
macro = {"gender": 0.30, "age": 0.5, "muscle": 0.5, "weight": 0.42, "proportions": 0.8, "height": 0.5,
         "cupsize": 0.22, "firmness": 0.6, "race": {"asian": 0.33, "caucasian": 0.34, "african": 0.33}}
if FICHE:
    macro.update(FICHE.get("corps", {}))
bm = HumanService.create_human(macro_detail_dict=macro)
TargetService = common.dyn("mpfb.services.targetservice", "TargetService")
FACE = {"l-eye-scale-incr": 0.9, "r-eye-scale-incr": 0.9, "l-eye-bag-decr": 1.0, "r-eye-bag-decr": 1.0,
        "head-age-decr": 0.45, "head-oval": 0.35, "mouth-angles-up": 0.8, "mouth-scale-horiz-decr": 0.25,
        "mouth-upperlip-volume-decr": 0.5, "mouth-lowerlip-volume-decr": 0.5, "nose-volume-decr": 0.5,
        "nose-scale-horiz-decr": 0.35, "nose-point-up": 0.3, "l-cheek-volume-incr": 0.25, "r-cheek-volume-incr": 0.25,
        "chin-prominent-decr": 0.2,
        "l-eye-height1-incr": 0.2, "r-eye-height1-incr": 0.2, "l-eye-height2-incr": 0.32, "r-eye-height2-incr": 0.32,
        "l-eye-height3-incr": 0.2, "r-eye-height3-incr": 0.2}
if PACKS:
    # visage moins rond (ovale, pommettes, menton plus net) et paupières un peu moins ouvertes
    for k_ in list(FACE):
        if "eye-height" in k_:
            FACE[k_] *= 0.85
    FACE.update({"head-age-decr": 0.10, "head-oval": 0.65, "l-cheek-volume-incr": 0.0, "r-cheek-volume-incr": 0.0,
                 "chin-prominent-decr": 0.0, "head-fat-decr": 0.35, "head-scale-horiz-decr": 0.30,
                 "l-cheek-bones-incr": 0.30, "r-cheek-bones-incr": 0.30, "chin-width-decr": 0.45,
                 "head-invertedtriangular": 0.28})
    if FICHE:
        FACE.update(FICHE.get("visage", {}))
    FACE = {k_: v_ for k_, v_ in FACE.items() if v_ > 0.0}
for tname, tw in FACE.items():
    tp = TargetService.target_full_path(tname)
    print("TARGET", tname, tp)
    TargetService.load_target(bm, tp, weight=tw, name=tname)
HumanService.add_builtin_rig(bm, "game_engine")
arm = bm.parent
for m in list(bm.modifiers):
    if m.type == 'MASK':
        bm.modifiers.remove(m)
bpy.context.view_layer.objects.active = bm
bm.select_set(True)
if bm.data.shape_keys:
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)

worn = {}
PIECES = []
if FICHE:
    # chaque pièce : {"cle": nom de matière, "pack": "suits02", "nom": dossier de l'élément, "type": "Clothes" ou "Hair"}
    for pc in FICHE.get("pieces", []):
        kind = pc.get("type", "Clothes")
        folder = os.path.join(PACKS, pc["pack"], "x", "hair" if kind == "Hair" else "clothes", pc["nom"])
        found = sorted(glob.glob(os.path.join(folder, "*.mhclo")))
        if not found:
            raise SystemExit("Pièce introuvable : " + folder)
        PIECES.append((pc["cle"], found[0], kind, pc))
elif PACKS:
    PIECES = [(k_, os.path.join(PACKS, r_), t_, {}) for k_, r_, t_ in [("tunique", "suits02/x/clothes/rehmanpolanski_viking_tunic/rehmanpolanski_viking_tunic.mhclo", "Clothes"),
                           ("pantalon", "suits02/x/clothes/rehmanpolanski_viking_pants/rehmanpolanski_viking_pants.mhclo", "Clothes"),
                           ("bottes", "suits02/x/clothes/rehmanpolanski_viking_boots/rehmanpolanski_viking_boots.mhclo", "Clothes"),
                           ("cheveux", "hair01/x/hair/culturalibre_hair_05/culturalibre_hair_05.mhclo", "Hair")]]
if PACKS:
    for key, path, kind, _pc in PIECES:
        worn[key] = HumanService.add_mhclo_asset(path, bm, asset_type=kind, subdiv_levels=0, material_type="NONE")
        print("WORN", key, worn[key].name, len(worn[key].data.vertices), [m.type for m in worn[key].modifiers], worn[key].parent.name if worn[key].parent else None)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = bm
    bm.select_set(True)

bone_names = {b.name for b in arm.data.bones}
gname = {g.index: g.name for g in bm.vertex_groups}
me = bm.data
def in_group(v, name, thr=0.5):
    gi = bm.vertex_groups[name].index
    return any(g.group == gi and g.weight > thr for g in v.groups)
def bone_weight(v, pred):
    return sum(g.weight for g in v.groups if gname[g.group] in bone_names and pred(gname[g.group]))
is_hand = lambda n: n.startswith(("hand_", "thumb_", "index_", "middle_", "ring_", "pinky_"))

mats = {}
def mat(name):
    if name not in mats:
        mats[name] = bpy.data.materials.new(name)
        me.materials.append(mats[name])
    return list(me.materials).index(mats[name])

eye_z = sum(v.co.z for v in me.vertices if in_group(v, "helper-l-eye")) / max(1, sum(1 for v in me.vertices if in_group(v, "helper-l-eye")))
eye_front = {}
for side in ["l", "r"]:
    vs = [v for v in me.vertices if in_group(v, "helper-%s-eye" % side)]
    ymin = min(v.co.y for v in vs); ymax = max(v.co.y for v in vs)
    cx = sum(v.co.x for v in vs) / len(vs); cz = sum(v.co.z for v in vs) / len(vs)
    eye_front[side] = (ymin, ymax, cx, cz)
print("EYE", eye_z, eye_front)

IRIS = 0.115
BROW_Z, BROW_ARCH = (0.0245, 0.0055) if PACKS else (0.0255, 0.0065)
SOFT = 2 if PACKS else 4
b = bmesh.new()
b.from_mesh(me)
b.verts.ensure_lookup_table()
dl = b.verts.layers.deform.verify()
gi = {g.name: g.index for g in bm.vertex_groups}
def w(v, name):
    return v[dl].get(gi[name], 0.0)
def bw(v, pred):
    return sum(wt for g, wt in v[dl].items() if gname[g] in bone_names and pred(gname[g]))
delete_groups = [g.name for g in bm.vertex_groups if g.name.startswith("Delete.")]
print("DELETE GROUPS", delete_groups)
keep_faces = {}
for f in b.faces:
    c = f.calc_center_median()
    vs = f.verts
    part = None
    if PACKS and (all(w(v, "helper-tights") > 0.5 for v in vs) or all(w(v, "helper-skirt") > 0.5 for v in vs)):
        part = None
    elif all(w(v, "helper-tights") > 0.5 for v in vs):
        part = "chemise" if c.z > 1.0 else ("ceinture" if c.z > 0.955 else ("pantalon" if c.z > 0.34 else "bottes"))
    elif all(w(v, "helper-skirt") > 0.5 for v in vs):
        part = ("tunique" if c.z > 0.815 else "lisere") if c.z > 0.775 else None
    elif all(w(v, "helper-hair") > 0.5 for v in vs):
        part = None
    elif PACKS and (all(w(v, "helper-l-eye") > 0.5 for v in vs) or all(w(v, "helper-r-eye") > 0.5 for v in vs)):
        part = None    # les yeux sont refaits plus bas, avec iris, pupille et reflet
    elif PACKS and (all(w(v, "helper-l-eyelashes-2") > 0.5 for v in vs) or all(w(v, "helper-r-eyelashes-2") > 0.5 for v in vs)):
        part = "cils"
    elif all(w(v, "helper-l-eye") > 0.5 for v in vs) or all(w(v, "helper-r-eye") > 0.5 for v in vs):
        side = "l" if c.x > 0 else "r"
        ymin, ymax, cx, cz = eye_front[side]
        front = max((v.co.y - ymin) / (ymax - ymin) for v in vs)
        part = "iris" if front < IRIS else "oeil"
    elif all(w(v, "body") > 0.5 for v in vs):
        hand = sum(bw(v, is_hand) for v in vs) / len(vs)
        hidden = PACKS and any(w(v, g) > 0.5 for v in vs for g in delete_groups)
        skin_from = (FICHE.get("peau_au_dessus", 1.30) if FICHE else 1.30) if PACKS else 1.365
        if (c.z > skin_from or hand > 0.3) and not hidden:
            part = "levres" if all(w(v, "lips") > 0.5 for v in vs) else "peau"
            if PACKS and all(w(v, "fingernails") > 0.5 for v in vs):
                part = "ongles"
    if part is None:
        keep_faces[f] = False
    else:
        keep_faces[f] = True
        f.material_index = mat(part)
        f.smooth = True
bmesh.ops.delete(b, geom=[f for f, k in keep_faces.items() if not k], context='FACES')
# les bottes sont un peu plus épaisses que la jambe
b.normal_update()
boots = list(me.materials).index(mats["bottes"]) if "bottes" in mats else -1
bv = set()
for f in b.faces:
    if f.material_index == boots:
        bv.update(f.verts)
for v in bv:
    v.co += v.normal * 0.007
tv = set()
cv = set()
loose = [list(me.materials).index(mats[n]) for n in ("tunique", "lisere") if n in mats]
shirt = list(me.materials).index(mats["chemise"]) if "chemise" in mats else -1
for f in b.faces:
    if f.material_index in loose:
        tv.update(f.verts)
    elif f.material_index == shirt:
        cv.update(f.verts)
for v in cv - tv:
    v.co += v.normal * 0.011
for v in tv:
    v.co += v.normal * (0.014 + 0.016 * max(0.0, min(1.0, (0.95 - v.co.z) / 0.17)))
# mesures de la tête
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import math
skin_i = list(me.materials).index(mats["peau"])
head_gi = gi["head"]
headv = [v for v in b.verts if v.co.z > eye_z - 0.09 and abs(v.co.x) < 0.12 and any(f.material_index == skin_i for f in v.link_faces)]
y_f = min(v.co.y for v in headv if eye_z + 0.02 < v.co.z < eye_z + 0.05)
y_b = max(v.co.y for v in headv)
z_top = max(v.co.z for v in headv)
print("HEAD eye_z %.3f front %.3f back %.3f top %.3f" % (eye_z, y_f, y_b, z_top))
def sstep(a, c, x):
    t = max(0.0, min(1.0, (x - a) / (c - a)))
    return t * t * (3 - 2 * t)
# visage adouci : les reliefs fins (narines, plis, lèvres) sont lissés, sauf le tour des yeux
lips_i = list(me.materials).index(mats["levres"])
def near_eye(co):
    return any(((co.x - e[2]) ** 2 + (co.z - e[3]) ** 2) ** 0.5 < 0.024 and co.y < -0.06 for e in eye_front.values())
soft = [v for v in b.verts if v.co.z > eye_z - 0.085 and abs(v.co.x) < 0.12 and not near_eye(v.co)
        and any(f.material_index in (skin_i, lips_i) for f in v.link_faces)
        and all(f.material_index in (skin_i, lips_i) for f in v.link_faces)]
for _ in range(SOFT):
    bmesh.ops.smooth_vert(b, verts=soft, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
b.normal_update()
if PACKS:
    # yeux refaits : globe, iris en deux tons, pupille et petit reflet, tournés très légèrement vers le nez
    cils_i = list(me.materials).index(mats["cils"])
    lash = set()
    for f in b.faces:
        if f.material_index == cils_i:
            lash.update(f.verts)
    for side, (ymin, ymax, cx, cz) in eye_front.items():
        base = max(v.co.y for v in lash if (v.co.x > 0) == (cx > 0))
        for v in lash:
            if (v.co.x > 0) == (cx > 0):      # cils raccourcis : un trait au bord de la paupière
                v.co.y = base + (v.co.y - base) * 0.85 - 0.0006
        R = (ymax - ymin) / 2.0
        centre = Vector((cx, (ymin + ymax) / 2.0, cz))
        fwd = Vector((-0.035 if cx > 0 else 0.035, -1.0, 0.0)).normalized()
        ax1 = fwd.cross(Vector((0, 0, 1))).normalized()
        ax2 = ax1.cross(fwd).normalized()
        t_i = math.asin(0.56); t_p = math.asin(0.21)
        rings = [(t_p * 0.5, "pupille"), (t_p, "pupille"), ((t_p + t_i) * 0.5, "iris"), (t_i * 0.86, "iris"), (t_i, "iris_bord"),
                 (0.78, "oeil"), (1.05, "oeil"), (1.4, "oeil"), (1.9, "oeil"), (2.5, "oeil")]
        SEG = 24
        def ring(phi, rad):
            return [b.verts.new(centre + rad * (math.sin(phi) * (math.cos(TAU_ * k / SEG) * ax1 + math.sin(TAU_ * k / SEG) * ax2) + math.cos(phi) * fwd)) for k in range(SEG)]
        TAU_ = math.pi * 2.0
        def face(vs_, name):
            f = b.faces.new(vs_)
            f.material_index = mat(name); f.smooth = True
            f.normal_update()
            if f.normal.dot(f.calc_center_median() - centre) < 0:
                f.normal_flip()
        pole = b.verts.new(centre + R * fwd)
        prev = None
        new_v = [pole]
        for phi, name in rings:
            cur = ring(phi, R); new_v += cur
            for k in range(SEG):
                if prev is None:
                    face((pole, cur[k], cur[(k + 1) % SEG]), name)
                else:
                    face((prev[k], cur[k], cur[(k + 1) % SEG], prev[(k + 1) % SEG]), name)
            prev = cur
        # reflet : petite calotte claire, en haut et du même côté pour les deux yeux
        hd = (fwd + 0.17 * Vector((1, 0, 0)) + 0.08 * Vector((0, 0, 1))).normalized()
        h1 = hd.cross(Vector((0, 0, 1))).normalized(); h2 = h1.cross(hd).normalized()
        hc = b.verts.new(centre + (R + 0.0006) * hd); new_v.append(hc)
        hr = [b.verts.new(centre + (R + 0.0006) * (math.cos(0.11) * hd + math.sin(0.11) * (math.cos(TAU_ * k / 10) * h1 + math.sin(TAU_ * k / 10) * h2))) for k in range(10)]
        new_v += hr
        for k in range(10):
            face((hc, hr[k], hr[(k + 1) % 10]), "reflet")
        for v in new_v:
            v[dl][gi["head"]] = 1.0
    b.normal_update()
# sourcils : deux rubans lisses posés sur la peau
bvh = BVHTree.FromBMesh(b)
brow_i = mat("sourcils")
def on_skin(x, z):
    hit = bvh.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))
    return hit[0] + Vector((0, -0.0014, 0))
for s_ in (-1, 1):
    N = 10
    tops = []; bots = []
    for k in range(N + 1):
        t = k / N
        x = s_ * (0.012 + 0.043 * t)
        zc = eye_z + BROW_Z + BROW_ARCH * math.sin(math.pi * min(1.0, t * 1.15) * 0.75) - 0.006 * t * t
        h = 0.0038 * (1.0 - 0.72 * t) + 0.0006
        tops.append(b.verts.new(on_skin(x, zc + h)))
        bots.append(b.verts.new(on_skin(x, zc - h)))
    for v in tops + bots:
        v[dl][head_gi] = 1.0
    for k in range(N):
        f = b.faces.new((tops[k], tops[k + 1], bots[k + 1], bots[k]))
        f.material_index = brow_i
        f.smooth = True
        f.normal_update()
        if f.normal.y > 0:
            f.normal_flip()
if not PACKS:
    # cheveux : la peau du crâne est dupliquée derrière une ligne de cheveux, gonflée, lissée, avec frange et chignon
    hair_i = mat("cheveux")
    def hairline(u):
        return eye_z + 0.066 - 0.070 * sstep(0.20, 0.40, u) - 0.085 * sstep(0.52, 0.70, u)
    def uu(co):
        return (co.y - y_f) / (y_b - y_f)
    src = [f for f in b.faces if f.material_index == skin_i and f.calc_center_median().z > eye_z - 0.10
           and abs(f.calc_center_median().x) < 0.12
           and not any(w(v, "ears") > 0.5 for v in f.verts)
           and f.calc_center_median().z > hairline(uu(f.calc_center_median()))]
    dup = bmesh.ops.duplicate(b, geom=src)
    hv = [e for e in dup["geom"] if isinstance(e, bmesh.types.BMVert)]
    hf = [e for e in dup["geom"] if isinstance(e, bmesh.types.BMFace)]
    he = [e for e in dup["geom"] if isinstance(e, bmesh.types.BMEdge)]
    b.normal_update()
    hfs = set(hf)
    edge_v = set()
    for e in he:
        if sum(1 for f in e.link_faces if f in hfs) < 2:
            edge_v.update(e.verts)
    ring2 = set()
    hvs = set(hv)
    for v in edge_v:
        for e in v.link_edges:
            o = e.other_vert(v)
            if o not in edge_v and o in hvs:
                ring2.add(o)
    for v in hv:
        k = sstep(eye_z, z_top, v.co.z)
        back = sstep(0.45, 0.9, uu(v.co))
        full = 0.017 + 0.010 * k + 0.012 * back
        amt = 0.006 if v in edge_v else (full * 0.6 if v in ring2 else full)
        v.co += v.normal * amt
    inner = [v for v in hv if v not in edge_v]
    for _ in range(3):
        bmesh.ops.smooth_vert(b, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for v in edge_v:
        u = uu(v.co)
        if u < 0.22:      # frange, en mèches
            v.co.z -= 0.014 + 0.007 * math.sin(v.co.x * 95.0 + 0.8)
            v.co.y -= 0.004
        elif u > 0.62:    # nuque
            v.co.z -= 0.018
            v.co.y += 0.006
    for f in hf:
        f.material_index = hair_i
        f.smooth = True
    top = z_top; low = eye_z - 0.03
    bun = bmesh.ops.create_uvsphere(b, u_segments=16, v_segments=10, radius=0.050)
    for v in bun["verts"]:
        v.co.x *= 1.05
        v.co.y = v.co.y * 0.85 + y_b + 0.030
        v.co.z += eye_z + 0.022
        v[dl][head_gi] = 1.0
        for f in v.link_faces:
            f.material_index = hair_i
            f.smooth = True
b.to_mesh(me)
b.free()
# ne garder que les groupes de sommets des os
for g in list(bm.vertex_groups):
    if g.name not in bone_names:
        bm.vertex_groups.remove(g)
bm.name = "Perso"
def flat_materials(obj, classify):
    """Remplace la matière texturée d'un habit par des aplats nommés, choisis face par face."""
    m = obj.data
    m.materials.clear()
    names = []
    bb = bmesh.new(); bb.from_mesh(m)
    uvl = bb.loops.layers.uv.active
    for f in bb.faces:
        u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops) if uvl else 0.0
        v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops) if uvl else 0.0
        n = classify(u, 1.0 - v, f.calc_center_median())
        if n not in names:
            names.append(n)
        f.material_index = names.index(n)
        f.smooth = True
    bb.to_mesh(m); bb.free()
    for n in names:
        m.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    for g in list(obj.vertex_groups):
        if g.name not in bone_names:
            obj.vertex_groups.remove(g)
    print("FLAT", obj.name, names)
def ample(obj, sp):
    """Coupe droite pour un pantalon ajusté. Sous la hauteur "reference" (haut de la cuisse, sous l'entrejambe),
    chaque jambe garde jusqu'à "ourlet" la section qu'elle a à cette hauteur, resserrée de "resserre" en bas :
    elle ne suit plus le genou ni le mollet. Les hanches et le haut des cuisses ne sont pas élargis.
    Le tissu est d'abord lissé ("lisser" passes) entre l'ourlet et "haut", pour ne plus dessiner le corps."""
    import math
    ref, hem, hi = sp.get("reference", 0.72), sp.get("ourlet", 0.15), sp.get("haut", 0.93)
    taper, extra = sp.get("resserre", 0.92), sp.get("jeu", 0.0)
    joints = [arm.matrix_world @ arm.data.bones[n].head_local for n in ("thigh_l", "calf_l", "foot_l")]
    def axis(z):
        a, c = (joints[0], joints[1]) if z >= joints[1].z else (joints[1], joints[2])
        t = min(1.0, max(0.0, (a.z - z) / (a.z - c.z)))
        return a.x + (c.x - a.x) * t, a.y + (c.y - a.y) * t
    def polar(co):
        ax, ay = axis(co.z)
        dx, dy = abs(co.x) - ax, co.y - ay
        return math.hypot(dx, dy), math.atan2(dy, dx)
    mb = bmesh.new(); mb.from_mesh(obj.data)
    legs = [v for v in mb.verts if abs(v.co.x) < 0.30]
    inner = [v for v in legs if hem + 0.02 < v.co.z < hi - 0.015]
    for _ in range(int(sp.get("lisser", 6))):
        bmesh.ops.smooth_vert(mb, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    # section de référence : rayon par direction autour de la jambe (les deux jambes ensemble, en miroir)
    bins = 24
    radius = [0.0] * bins
    for v in legs:
        if abs(v.co.z - ref) < 0.03:
            r, a = polar(v.co)
            k = int((a + math.pi) / (2 * math.pi) * bins) % bins
            radius[k] = max(radius[k], r)
    for k in range(bins):
        if radius[k] == 0.0:
            radius[k] = max(radius[(k - 1) % bins], radius[(k + 1) % bins])
    radius = [(radius[(k - 1) % bins] + 2 * radius[k] + radius[(k + 1) % bins]) / 4 for k in range(bins)]
    print("DROIT section de référence, rayon de %.3f à %.3f" % (min(radius), max(radius)))
    for v in legs:
        z = v.co.z
        k = sstep(hem, hem + 0.03, z) * (1.0 - sstep(ref - 0.02, ref + 0.06, z))
        if k <= 0.0:
            continue
        r, a = polar(v.co)
        f = (a + math.pi) / (2 * math.pi) * bins - 0.5
        k0 = int(math.floor(f)) % bins
        target = radius[k0] + (radius[(k0 + 1) % bins] - radius[k0]) * (f - math.floor(f))
        target = target * (1.0 + (taper - 1.0) * min(1.0, max(0.0, (ref - z) / (ref - hem)))) + extra
        rn = r + (target - r) * k
        ax, ay = axis(z)
        s = 1.0 if v.co.x >= 0.0 else -1.0
        v.co.x = s * (ax + math.cos(a) * rn)
        v.co.y = ay + math.sin(a) * rn
    mb.to_mesh(obj.data); mb.free()
def tunic_zone(x, y, c):
    # repères lus sur la texture d'origine : ceinture en bande à droite et rectangle en bas à droite,
    # sous-manches dans les deux carrés du bas ; le reste (corps, mancherons, jupe) est d'une seule teinte
    if y > 0.72:
        return "chemise" if x < 0.55 else "ceinture"
    if x > 0.86:
        return "ceinture"
    return "tunique"
if FICHE:
    # pièces de la fiche : un aplat par pièce, du nom de sa clé ; "gonfler" l'écarte du corps (en mètres)
    for key, _path, _kind, pc in PIECES:
        if pc.get("gonfler"):
            mb = bmesh.new(); mb.from_mesh(worn[key].data); mb.normal_update()
            for v in mb.verts:
                v.co += v.normal * pc["gonfler"]
            mb.to_mesh(worn[key].data); mb.free()
        if pc.get("ample"):
            ample(worn[key], pc["ample"])
        flat_materials(worn[key], lambda x, y, c, k_=key: k_)
        if pc.get("usure"):
            import usure
            usure.bake(worn[key], pc["usure"], os.path.splitext(os.environ["FICHE"])[0] + "_" + key + "_usure.png")
elif PACKS:
    flat_materials(worn["tunique"], tunic_zone)
    # la jupe s'évase un peu vers l'ourlet (ceinture et lanière comprises) et le pantalon se resserre
    # dessous, pour que les cuisses ne traversent pas la tunique à la marche
    def push(obj, amount):
        mb = bmesh.new(); mb.from_mesh(obj.data)
        for v in mb.verts:
            a = amount(v.co)
            if a:
                r = v.co.copy(); r.z = 0.0
                r.x -= 0.097 if v.co.x > 0 else -0.097   # axe de chaque cuisse
                if obj is worn["tunique"]:
                    r = v.co.copy(); r.z = 0.0            # axe du corps
                if r.length > 0.005:
                    v.co += r.normalized() * a
        mb.to_mesh(obj.data); mb.free()
    push(worn["tunique"], lambda co: 0.028 * min(1.0, max(0.0, (0.93 - co.z) / 0.22)))
    push(worn["pantalon"], lambda co: -0.016 * min(1.0, max(0.0, (co.z - 0.60) / 0.08)) if co.z < 0.97 else 0.0)
    # sous la ceinture, la jupe suit surtout la cuisse de son côté (les deux au milieu)
    tun = worn["tunique"]
    vg = {n: (tun.vertex_groups.get(n) or tun.vertex_groups.new(name=n)) for n in ("pelvis", "thigh_l", "thigh_r")}
    for v in tun.data.vertices:
        z = v.co.z
        if z < 0.95:
            t = min(1.0, (0.95 - z) / 0.15)
            k = 0.9 * t * t * (3 - 2 * t)
            # sur le côté (au-delà de la cuisse), la jupe suit moins la jambe : elle ne se soulève plus « en aile »
            side = max(0.0, min(1.0, (abs(v.co.x) - 0.13) / 0.07))
            k *= 1.0 - 0.45 * side * side * (3 - 2 * side)
            # passage plus doux d'une cuisse à l'autre au milieu : plus de pli marqué entre les jambes
            left = 0.5 + 0.5 * max(-1.0, min(1.0, v.co.x / 0.09))
            for g in tun.vertex_groups:
                g.remove([v.index])
            vg["pelvis"].add([v.index], 1.0 - k, 'REPLACE')
            if k * left > 0.001:
                vg["thigh_l"].add([v.index], k * left, 'REPLACE')
            if k * (1.0 - left) > 0.001:
                vg["thigh_r"].add([v.index], k * (1.0 - left), 'REPLACE')
    flat_materials(worn["pantalon"], lambda x, y, c: "pantalon")
    flat_materials(worn["bottes"], lambda x, y, c: "bottes")
    flat_materials(worn["cheveux"], lambda x, y, c: "cheveux")
for bn in ["spine_03","neck_01","head","clavicle_l","upperarm_l","lowerarm_l","hand_l","thigh_l","calf_l","foot_l"]:
    bb = arm.data.bones[bn]; h = arm.matrix_world @ bb.head_local
    print("BONE %-12s (%.3f %.3f %.3f)" % (bn, h.x, h.y, h.z))
for zz in [1.50, 1.46, 1.42, 1.38, 1.34, 1.30, 1.2, 1.1, 1.0, 0.9]:
    vs = [v.co for v in me.vertices if abs(v.co.z - zz) < 0.012]
    if vs: print("SLICE z=%.2f halfwidth %.3f depth [%.3f %.3f]" % (zz, max(abs(c.x) for c in vs), min(c.y for c in vs), max(c.y for c in vs)))
print("ZMAX", max(v.co.z for v in me.vertices), "ZMIN", min(v.co.z for v in me.vertices))
print("PARTS", [m.name for m in me.materials], len(me.vertices), len(me.polygons))
bpy.ops.object.select_all(action='DESELECT')
bm.select_set(True); arm.select_set(True)
for o in worn.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False, export_skins=True, export_yup=True)
print("WROTE", out)

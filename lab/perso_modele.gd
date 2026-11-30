extends "res://lab/perso_cape.gd"
## Personnage modelé : corps généré avec MPFB (MakeHuman, éléments CC0), habillé, avec squelette.
## La marche est la même que celle du personnage fait par code, appliquée aux os.

const MODEL := "res://assets/models/mpfb/perso_mpfb.glb"
const MODEL_PACKS := "res://assets/models/mpfb/perso_mpfb_packs.glb"
const SIZE := 1.06
const DETAIL_SHADER := preload("res://lab/perso_detail.gdshader")
const DETAIL_DIR := "res://assets/models/mpfb/detail_%s.png"
const GAP := 2.3

var _sk: Skeleton3D
var _order: PackedInt32Array
var _aim := {}       # os -> direction voulue (repère du modèle)
var _turn := {}      # os -> rotation ajoutée (repère du modèle)
var _child := {}     # os -> os enfant qui donne sa direction
var model_path := MODEL   # MODEL_PACKS : habits et cheveux des packs MakeHuman (CC0)
var _curl := {}      # os des doigts -> légère flexion (repère de l'os)
## Fiche du personnage (JSON lu par tools/perso/build_mpfb.py et par ce script) : "modele", "couleurs"
## (matière -> [r, v, b]), "reliefs" (matière -> image), "tete" (échelle). Vide : premier personnage (médiéval).
var fiche := {}

static func _rgb(v: Variant) -> Color:
	return Color(float(v[0]), float(v[1]), float(v[2]))

func setup(solid_fn: Callable, cloth: Color) -> void:
	_solid = solid_fn
	_body = _node(self, Vector3.ZERO)
	var sheet_of := {}
	if not fiche.is_empty():
		model_path = fiche["modele"]
		sheet_of = fiche.get("reliefs", {})
	elif model_path == MODEL_PACKS:
		for key in ["tunique", "pantalon", "bottes"]:
			sheet_of[key] = DETAIL_DIR % key
	var given: Dictionary = fiche.get("couleurs", {})
	var scene: Node3D = (load(model_path) as PackedScene).instantiate()
	scene.scale = Vector3.ONE * SIZE
	_body.add_child(scene)
	_sk = scene.find_children("*", "Skeleton3D", true, false)[0]
	var skin := _rgb(given["peau"]) if given.has("peau") else Color(0.90, 0.72, 0.58)
	var linen := Color(0.88, 0.84, 0.74)
	var leather := Color(0.40, 0.27, 0.19)
	var hair := _rgb(given["cheveux"]) if given.has("cheveux") else Color(0.26, 0.18, 0.14)
	var colors := {
		"peau": skin, "levres": skin.lerp(Color(0.78, 0.42, 0.40), 0.10), "sourcils": hair.lightened(0.08),
		"bottes": leather, "chemise": linen.darkened(0.06), "pantalon": Color(0.22, 0.25, 0.33),
		"tunique": linen, "cheveux": hair, "ceinture": leather.darkened(0.12), "iris": Color(0.20, 0.14, 0.12), "oeil": Color(0.93, 0.92, 0.90), "lisere": cloth.darkened(0.08),
	}
	var fine := model_path == MODEL_PACKS or not fiche.is_empty()
	if fine:
		colors["chemise"] = Color(0.37, 0.43, 0.53)
		colors["oeil"] = Color(0.88, 0.87, 0.85)
		colors["iris"] = Color(0.46, 0.33, 0.17)
		colors["iris_bord"] = Color(0.24, 0.16, 0.10)
		colors["pupille"] = Color(0.05, 0.04, 0.05)
		colors["reflet"] = Color(1.0, 1.0, 1.0)
		colors["cils"] = hair.darkened(0.35)
		colors["ongles"] = skin.lightened(0.18)
		colors["levres"] = skin.lerp(Color(0.80, 0.42, 0.40), 0.16)
	for key in given:
		colors[key] = _rgb(given[key])
	var belt := PackedVector3Array()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		# les habits des packs gardent le relief de leur texture d'origine (galons, coutures, lanières)
		var names: Array = []
		for i in mi.mesh.get_surface_count():
			names.append(mi.mesh.surface_get_material(i).resource_name)
		var sheet := ""
		for key in sheet_of:
			if names.has(key):
				sheet = key
		for i in mi.mesh.get_surface_count():
			var m := _mat(colors.get(names[i], Color.MAGENTA))
			if fine and names[i] == "cheveux":
				# cheveux en dégradé : racines plus sombres, mèches du dessus éclaircies par la lumière
				m = _mat(hair.darkened(0.22), hair.lightened(0.16), 1.50, 1.70)
			if sheet != "":
				m.shader = DETAIL_SHADER
				var spec: Variant = sheet_of[sheet]
				m.set_shader_parameter("detail_tex", load(spec if spec is String else spec["image"]))
				m.set_shader_parameter("detail_amount", 1.0)
				if spec is Dictionary:
					# zones de la carte : panneau, ligne, lumière (voir tools/perso/detail_maps.py)
					for zone: Array in [["panneau", "color_zone", "zone_amount"], ["ligne", "color_line", "line_amount"], ["lumiere", "color_light", "light_amount"]]:
						if spec.has(zone[0]):
							m.set_shader_parameter(zone[1], _rgb(spec[zone[0]]))
							m.set_shader_parameter(zone[2], 1.0)
					m.set_shader_parameter("light_energy", float(spec.get("eclat", 2.0)))
					# usure de l'habit (tools/perso/usure.py) : tissu élimé, teintes du pantalon et des bottes, lumières éteintes
					if spec.has("usure"):
						var wear: Dictionary = spec["usure"]
						m.set_shader_parameter("wear_tex", load(wear["image"]))
						m.set_shader_parameter("wear_amount", float(wear.get("force", 1.0)))
						m.set_shader_parameter("fade", float(wear.get("passe", 0.0)))
						m.set_shader_parameter("lights_awake", float(wear.get("lumieres_eveillees", 0.0)))
						for tint: Array in [["pantalon", "color_trousers"], ["bottes", "color_boots"], ["fil", "color_worn"]]:
							if wear.has(tint[0]):
								m.set_shader_parameter(tint[1], _rgb(wear[tint[0]]))
				if names[i] == "tunique":
					m.set_shader_parameter("color_zone", Color(0.47, 0.34, 0.25))
					m.set_shader_parameter("zone_amount", 1.0)
			mi.set_surface_override_material(i, m)
		if fine and names.has("ceinture"):
			belt = mi.mesh.surface_get_arrays(names.find("ceinture"))[Mesh.ARRAY_VERTEX]
		mi.extra_cull_margin = 0.5
	# ordre des os : parents avant enfants
	var pending: Array = range(_sk.get_bone_count())
	var done := {}
	while not pending.is_empty():
		for i in pending.duplicate():
			var p := _sk.get_bone_parent(i)
			if p < 0 or done.has(p):
				_order.append(i)
				done[i] = true
				pending.erase(i)
	for pair in [["thigh", "calf"], ["calf", "foot"], ["upperarm", "lowerarm"], ["lowerarm", "hand"]]:
		for sd in ["_l", "_r"]:
			_child[_sk.find_bone(pair[0] + sd)] = _sk.find_bone(pair[1] + sd)
	for bn in ["foot_l", "ball_l", "foot_r", "ball_r"]:
		_feet[_sk.find_bone(bn)] = _sk.get_bone_global_rest(_sk.find_bone(bn)).origin.y * SIZE
	# doigts détendus : chaque phalange se replie un peu vers la paume (tournée vers le sol au repos)
	var fingers := ["index", "middle", "ring", "pinky"]
	for sd in ["_l", "_r"]:
		for fi in fingers.size():
			for k in 3:
				var bi := _sk.find_bone("%s_0%d%s" % [fingers[fi], k + 1, sd])
				if bi < 0:
					continue
				var gr := _sk.get_bone_global_rest(bi)
				var nx := _sk.find_bone("%s_0%d%s" % [fingers[fi], k + 2, sd])
				var dir := (_sk.get_bone_global_rest(nx).origin - gr.origin) if nx >= 0 else (gr.origin - _sk.get_bone_global_rest(_sk.get_bone_parent(bi)).origin)
				var axis := dir.normalized().cross(Vector3.DOWN).normalized()
				var bend: float = [0.30, 0.50, 0.35][k] * (1.0 + 0.12 * fi)
				var gb := gr.basis.orthonormalized()
				_curl[bi] = gb.inverse() * Basis(axis, bend) * gb
	_sk.set_bone_pose_scale(_sk.find_bone("head"), Vector3.ONE * float(fiche.get("tete", 1.08 if fine else 1.13)))
	# la cape et ses accessoires suivent le haut du dos
	var att := BoneAttachment3D.new()
	att.bone_name = "spine_03"
	_sk.add_child(att)
	var rest := _sk.get_bone_global_rest(_sk.find_bone("spine_03"))
	var holder := Node3D.new()
	holder.transform = rest.affine_inverse() * Transform3D(Basis().scaled(Vector3.ONE / SIZE), Vector3.ZERO)
	att.add_child(holder)
	_torso = holder
	var gold := Color(0.86, 0.68, 0.32)
	# cape posée sur les épaules et portée dans le dos : [demi-largeur, profondeur dos, profondeur devant, hauteur]
	var rows := [[0.075, 0.050, 0.100, 1.500], [0.143, 0.080, 0.118, 1.482], [0.212, 0.102, 0.130, 1.452],
		[0.276, 0.119, 0.144, 1.408], [0.306, 0.129, 0.164, 1.340], [0.316, 0.136, 0.186, 1.250],
		[0.319, 0.149, 0.192, 1.100], [0.324, 0.172, 0.192, 0.920], [0.335, 0.198, 0.198, 0.740],
		[0.350, 0.220, 0.208, 0.580], [0.358, 0.228, 0.212, 0.520]]
	if not fiche.is_empty():
		_fiche_pieces()
	elif fine:
		_soft_cape(rows, cloth, gold)
		_pouch(belt, leather, gold)
	else:
		_garment(_drape(rows, 56, 0.07, GAP), _cape_mat(cloth.darkened(0.25), cloth, 0.50, 1.45), 1.0)
		_garment(_drape(rows, 56, 0.07, GAP, true), _cape_mat(cloth.darkened(0.45)), 0.992)
		_garment(_drape([[0.347, 0.217, 0.206, 0.60], [0.359, 0.229, 0.213, 0.515]], 56, 0.07, GAP), _cape_mat(cloth.lightened(0.45)), 1.012)
		_garment(_drape([[0.342, 0.209, 0.202, 0.655], [0.345, 0.213, 0.204, 0.628]], 56, 0.07, GAP), _cape_mat(gold.darkened(0.05)), 1.014)
		_garment(_drape([[0.070, 0.046, 0.095, 1.522], [0.105, 0.060, 0.106, 1.494], [0.150, 0.076, 0.114, 1.470]], 32, 0.0, 0.0), _mat(cloth.lightened(0.32)), 1.02)
		_part(holder, _sphere(0.13, 18), cloth.darkened(0.12), Vector3(0, 1.425, -0.105), Vector3(1.12, 0.62, 0.74))
		_part(holder, _sphere(0.095, 14), cloth.darkened(0.30), Vector3(0, 1.448, -0.110), Vector3(1.0, 0.42, 0.66))
	if fiche.is_empty():
		_part(holder, _sphere(0.022, 12), gold, Vector3(0, 1.488, 0.108), Vector3(1.0, 1.0, 0.45))
	pose(0.0, 0.0)

## Pièces faites par code pour un personnage décrit par une fiche.
func _fiche_pieces() -> void:
	if fiche.has("manteau_petales"):
		_petal_mantle(fiche["manteau_petales"])
	if fiche.has("saule"):
		_willow(fiche["saule"])
	if fiche.has("cosse"):
		_seed_pod(fiche["cosse"])

const POD_SHADER := preload("res://lab/cosse.gdshader")
var _sprout: Node3D

## Feuilles de saule : de longues feuilles étroites pendent d'un petit col dans le dos, entre les bras,
## et flottent chacune à son rythme. Leur nervure luit doucement.
func _willow(spec: Dictionary) -> void:
	var col := _rgb(spec["couleur"])
	var tip := _rgb(spec.get("couleur_pointe", spec["couleur"]))
	var green := _rgb(spec.get("col", [0.50, 0.68, 0.44]))
	var light := _rgb(spec.get("nervure", [1.0, 0.9, 0.7]))
	var energy := float(spec.get("eclat", 1.2))
	var count := float(spec.get("nombre", 7))
	var gap := float(spec.get("ecart", 0.056))
	var low := float(spec.get("pointe", 0.62))
	var back := [[0.200, 0.108, 0.10, 1.430], [0.205, 0.116, 0.10, 1.380], [0.208, 0.118, 0.10, 1.300],
		[0.210, 0.116, 0.10, 1.150], [0.212, 0.124, 0.10, 1.000], [0.216, 0.142, 0.10, 0.880],
		[0.222, 0.160, 0.10, 0.760], [0.228, 0.176, 0.10, 0.640], [0.232, 0.184, 0.10, 0.540]]
	# deux nappes décalées d'une demi-feuille : celles du dessus couvrent les jours de celles du dessous
	for layer in 2:
		var rows := []
		for r: Array in back:
			rows.append([r[0], r[1] + 0.012 * layer, r[2], r[3]])
		for inside: bool in [false, true]:
			var m := _cape_mat(tip.darkened(0.30) if inside else tip, col.darkened(0.30) if inside else col, low, 1.40)
			m.set_shader_parameter("strands", Vector4(count - layer, gap, gap * (0.46 - 0.04 * layer), 1.435))
			m.set_shader_parameter("strand_tip", low + 0.12 * (1 - layer))
			m.set_shader_parameter("petal_bulge", 0.0)
			m.set_shader_parameter("vein_color", light)
			m.set_shader_parameter("vein", 0.0 if inside else 1.0)
			m.set_shader_parameter("vein_energy", energy)
			m.set_shader_parameter("fold_shade", 0.10)
			m.set_shader_parameter("grain", 0.06)
			m.set_shader_parameter("motion_scale", 1.0 + 0.15 * layer)
			_garment(_drape_soft(rows, 320, 0.0, 0.0, inside, INF, -INF, 2.0), m, 0.994 if inside else 1.0)
	_leaf_collar(green, light, energy)

## Petit col de feuille à pointes, posé sur les épaules (l'épaule reste dégagée).
func _leaf_collar(green: Color, light: Color, energy: float, depth: float = 0.040) -> void:
	var yoke := [[0.066, 0.058, 0.074, 1.518], [0.110, 0.082, 0.096, 1.494], [0.160, 0.096, 0.106, 1.476],
		[0.200, 0.104, 0.114, 1.454], [0.232, 0.110, 0.122, 1.427], [0.250, 0.114, 0.130, 1.390]]
	for inside: bool in [false, true]:
		var m := _cape_mat(green.darkened(0.35) if inside else green.darkened(0.12), green.darkened(0.35) if inside else green.lightened(0.10), 1.40, 1.50)
		m.set_shader_parameter("sepal", Vector3(1.457 - depth, depth, 6.0))
		m.set_shader_parameter("vein_color", light)
		m.set_shader_parameter("vein", 0.0 if inside else 0.8)
		m.set_shader_parameter("vein_energy", energy * 0.6)
		m.set_shader_parameter("grain", 0.06)
		_garment(_drape_soft(yoke, 96, 0.010, 0.0, inside, INF, -INF, 1.4), m, 0.994 if inside else 1.0)

## Cosse portée sur le dos comme un sac : une graine allongée, à écailles, dont les sillons luisent, nichée dans
## une bractée verte du côté du dos ; deux sangles font le tour de l'épaule et repassent sous le bras ;
## une jeune pousse sort du haut et se balance à la marche.
func _seed_pod(spec: Dictionary) -> void:
	var col := _rgb(spec["couleur"])
	var top := _rgb(spec.get("couleur_haut", spec["couleur"]))
	var light := _rgb(spec.get("lumiere", [0.6, 1.0, 0.85]))
	var strap := _rgb(spec.get("bretelles", [0.70, 0.56, 0.34]))
	var leaf := _rgb(spec.get("pousse", [0.50, 0.74, 0.40]))
	var husk := _rgb(spec.get("enveloppe", spec.get("pousse", [0.50, 0.74, 0.40])))
	var energy := float(spec.get("eclat", 2.0))
	# la cosse : large en haut, en pointe en bas, un peu aplatie, inclinée pour suivre le creux du dos
	var cy := 1.265
	var half := 0.185
	# point de la coque : t du haut (0) à la pointe (1), b autour ; `grow` écarte la surface (bractée)
	var surf := func(t: float, b: float, grow: float) -> Vector3:
		var r := pow(sin(PI * pow(t, 0.72)), 0.75)
		# trois écailles : la coque se creuse un peu le long des sillons
		var k := 1.0 - 0.05 * pow(absf(cos(2.0 * (b + 0.63 * sin(PI * t)))), 6.0) * sin(PI * t)
		return Vector3(cos(b) * (0.112 * r * k + grow), cy + half - 2.0 * half * t + grow * maxf(1.0 - 4.0 * t, 0.0),
			-0.160 + 0.042 * t - 0.010 * sin(PI * t) + sin(b) * (0.076 * r * k + grow))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := 22
	var seg := 36
	for j in rings + 1:
		var t := float(j) / rings
		for i in seg + 1:
			st.set_uv(Vector2(float(i) / seg, t))
			st.add_vertex(surf.call(t, TAU * i / seg, 0.0))
	for j in rings:
		for i in seg:
			var a0 := j * (seg + 1) + i
			st.add_index(a0); st.add_index(a0 + 1); st.add_index(a0 + seg + 1)
			st.add_index(a0 + 1); st.add_index(a0 + seg + 2); st.add_index(a0 + seg + 1)
	st.generate_normals()
	var pm := _mat(col, top, 0.0, 1.0)
	pm.shader = POD_SHADER
	pm.set_shader_parameter("glow_color", light)
	pm.set_shader_parameter("glow_energy", energy)
	var pod := MeshInstance3D.new()
	pod.mesh = st.commit()
	pod.material_override = pm
	pod.extra_cull_margin = 0.5
	_torso.add_child(pod)
	# bractée : une enveloppe verte coiffe le haut de la cosse et descend du côté du dos, où elle la porte
	var bt := SurfaceTool.new()
	bt.begin(Mesh.PRIMITIVE_TRIANGLES)
	bt.set_smooth_group(0)
	var brings := 12
	var bseg := 60
	for face in 2:
		for j in brings + 1:
			for i in bseg + 1:
				var b := TAU * i / bseg
				# longueur de l'enveloppe selon le côté : courte et dentelée vers l'extérieur, longue contre le dos
				var reach := 0.075 + 0.045 * absf(cos(2.5 * b)) + 0.63 * smoothstep(-0.45, 0.75, sin(b))
				bt.add_vertex(surf.call(reach * j / brings, b, 0.007 - 0.001 * face))
	for face in 2:
		for j in brings:
			for i in bseg:
				var a0 := face * (brings + 1) * (bseg + 1) + j * (bseg + 1) + i
				var b0 := a0 + bseg + 1
				if face == 0:
					bt.add_index(a0); bt.add_index(a0 + 1); bt.add_index(b0)
					bt.add_index(a0 + 1); bt.add_index(b0 + 1); bt.add_index(b0)
				else:
					bt.add_index(a0); bt.add_index(b0); bt.add_index(a0 + 1)
					bt.add_index(a0 + 1); bt.add_index(b0); bt.add_index(b0 + 1)
	bt.generate_normals()
	var bract := MeshInstance3D.new()
	bract.mesh = bt.commit()
	bract.material_override = _mat(husk.darkened(0.15), husk.lightened(0.10), 1.10, 1.46)
	_torso.add_child(bract)
	# sangles : de la bractée, par-dessus l'épaule, le long de la poitrine, puis sous le bras jusqu'au bas de la
	# cosse, comme celles d'un sac (points relevés sur le corps mesuré en pose, avec 1 cm de jeu)
	var path := [Vector3(0.088, 1.330, -0.108), Vector3(0.110, 1.390, -0.106), Vector3(0.122, 1.437, -0.096),
		Vector3(0.128, 1.464, -0.048), Vector3(0.130, 1.476, 0.004), Vector3(0.128, 1.460, 0.048),
		Vector3(0.124, 1.435, 0.087), Vector3(0.118, 1.400, 0.110), Vector3(0.112, 1.360, 0.132),
		Vector3(0.106, 1.320, 0.152), Vector3(0.106, 1.280, 0.167), Vector3(0.116, 1.245, 0.157),
		Vector3(0.137, 1.212, 0.125), Vector3(0.159, 1.185, 0.061), Vector3(0.154, 1.165, 0.019),
		Vector3(0.139, 1.152, -0.010), Vector3(0.102, 1.145, -0.046), Vector3(0.082, 1.150, -0.080),
		Vector3(0.054, 1.160, -0.112)]
	for s in [1.0, -1.0]:
		var band := MeshInstance3D.new()
		band.mesh = _ribbon(_smooth(path, 4), 0.024, s, false, true)
		band.material_override = _mat(strap)
		_torso.add_child(band)
		# un bourgeon de lumière ferme chaque sangle sur la poitrine
		_glow_bead(_torso, Vector3(0.106 * s, 1.322, 0.155), 0.008, light, energy)
	# jeune pousse : une tige fine et deux feuilles, avec un point de lumière à leur naissance
	_sprout = _node(_torso, surf.call(0.0, 0.0, 0.007))
	var stem := [Vector3(0, 0, 0), Vector3(0.014, 0.045, -0.006), Vector3(0.040, 0.090, -0.010), Vector3(0.068, 0.128, -0.008)]
	var sm := MeshInstance3D.new()
	sm.mesh = _ribbon(_smooth(stem, 3), 0.007, 1.0, true)
	sm.material_override = _mat(leaf.darkened(0.15))
	_sprout.add_child(sm)
	for side in [1.0, -1.0]:
		var lf := _part(_sprout, _sphere(0.5, 14), leaf, stem[3] + Vector3(0.034 * side, 0.020, 0.0), Vector3(0.080, 0.012, 0.040))
		lf.rotation = Vector3(0.25, 0.3 * side, 0.55 * side)
	_glow_bead(_sprout, stem[3] + Vector3(0, 0.004, 0), 0.008, light, energy)
	if spec.has("col"):
		_leaf_collar(_rgb(spec["col"]), light, energy * 0.5, 0.030)

## Petite perle de lumière (bourgeon).
func _glow_bead(parent: Node3D, at: Vector3, radius: float, light: Color, energy: float) -> void:
	var bud := MeshInstance3D.new()
	bud.mesh = _sphere(radius, 10)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = light
	bm.emission_enabled = true
	bm.emission = light
	bm.emission_energy_multiplier = energy
	bud.material_override = bm
	bud.position = at
	parent.add_child(bud)

## Adoucit une suite de points (courbe de Catmull-Rom), `sub` points par intervalle.
static func _smooth(points: Array, sub: int) -> Array:
	var out := []
	var n := points.size()
	for j in n - 1:
		var p0: Vector3 = points[maxi(j - 1, 0)]
		var p1: Vector3 = points[j]
		var p2: Vector3 = points[j + 1]
		var p3: Vector3 = points[mini(j + 2, n - 1)]
		for k in sub:
			var t := float(k) / sub
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	out.append(points[n - 1])
	return out

## Ruban plat qui suit une suite de points (sangle), ou petite tige ronde (`round`). `side` = -1 : en miroir.
## `wrap` : le ruban reste à plat sur le buste tout autour (sa largeur suit la surface du corps) ; sinon sa
## largeur reste de gauche à droite.
func _ribbon(points: Array, width: float, side: float = 1.0, round: bool = false, wrap: bool = false) -> ArrayMesh:
	var n := points.size()
	var around := 6 if round else 2
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	# un ruban plat a deux faces, chacune avec ses points et sa normale ; la face du dessous est à peine en retrait
	for face in (1 if round else 2):
		for j in n:
			var p: Vector3 = points[j]
			var dir: Vector3 = ((points[mini(j + 1, n - 1)] as Vector3) - (points[maxi(j - 1, 0)] as Vector3)).normalized()
			var ax := Vector3.RIGHT
			var out := Vector3.ZERO
			if wrap:
				# normale approchée du buste : une ellipse vue de dessus, qui se redresse au-dessus des épaules
				out = Vector3(p.x / 0.0256, maxf(p.y - 1.40, 0.0) / 0.0049, (p.z - 0.04) / 0.0132).normalized()
				ax = out.cross(dir).normalized()
			var up := ax.cross(dir).normalized()
			if up.dot(out) < 0.0:
				up = -up
			for i in around + 1:
				var o := ax * width * (float(i) / around - 0.5)
				var nrm := up if face == 0 else -up
				if round:
					var b := TAU * i / around
					nrm = ax * cos(b) + up * sin(b)
					o = nrm * width * 0.5
				var v := p + o - up * 0.0015 * face
				vs.append(Vector3(v.x * side, v.y, v.z))
				ns.append(Vector3(nrm.x * side, nrm.y, nrm.z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vs.size():
		st.set_normal(ns[i])
		st.add_vertex(vs[i])
	for face in (1 if round else 2):
		for j in n - 1:
			for i in around:
				var a0 := face * n * (around + 1) + j * (around + 1) + i
				var b0 := a0 + around + 1
				for tri: Array in [[a0, a0 + 1, b0], [a0 + 1, b0 + 1, b0]]:
					# sens des points : la face visible est celle de la normale (sens horaire vu de face)
					var g := (vs[tri[1]] - vs[tri[0]]).cross(vs[tri[2]] - vs[tri[0]])
					if g.dot(ns[tri[0]] + ns[tri[1]] + ns[tri[2]]) > 0.0:
						tri = [tri[0], tri[2], tri[1]]
					for id: int in tri:
						st.add_index(id)
	return st.commit()

## Manteau de pétales : une collerette découpée en pointes posée sur les épaules, et trois pétales qui se
## recouvrent dans le dos, entre les bras (les bras restent libres). Leurs nervures luisent doucement.
## Les rangées sont ajustées au corps mesuré en pose (tools/perso/mesure_corps.gd), avec 1 à 2 cm de jeu.
func _petal_mantle(spec: Dictionary) -> void:
	var col := _rgb(spec["couleur"])
	var tip := _rgb(spec.get("couleur_pointe", spec["couleur"]))
	var green := _rgb(spec.get("collerette", [0.40, 0.58, 0.42]))
	var light := _rgb(spec.get("nervure", [1.0, 0.9, 0.7]))
	var energy := float(spec.get("eclat", 1.2))
	var long_tip := float(spec.get("pointe", 0.60))
	var short_tip := float(spec.get("pointe_cotes", 0.86))
	# dos entre les bras : [demi-largeur, profondeur dos, profondeur devant, hauteur]
	var back := [[0.200, 0.108, 0.10, 1.430], [0.205, 0.116, 0.10, 1.380], [0.208, 0.118, 0.10, 1.300],
		[0.210, 0.116, 0.10, 1.150], [0.212, 0.124, 0.10, 1.000], [0.216, 0.142, 0.10, 0.880],
		[0.222, 0.160, 0.10, 0.760], [0.228, 0.176, 0.10, 0.640], [0.232, 0.184, 0.10, 0.560]]
	var over := []
	for r: Array in back:
		over.append([r[0], r[1] + 0.012, r[2], r[3]])
	# deux pétales de côté dessous, un grand pétale au milieu par-dessus ; chacun a son envers plus sombre
	for layer: Array in [[back, 0.112, 0.082, short_tip, 1.0], [over, 0.0, 0.118, long_tip, 0.0]]:
		for inside: bool in [false, true]:
			var m := _cape_mat(tip.darkened(0.30) if inside else tip, col.darkened(0.30) if inside else col, float(layer[3]), 1.40)
			m.set_shader_parameter("petal_shape", Vector4(float(layer[1]), float(layer[2]), 1.435, float(layer[3])))
			m.set_shader_parameter("petal_pair", float(layer[4]))
			m.set_shader_parameter("petal_bulge", 0.016)
			m.set_shader_parameter("motion_scale", 0.70)
			m.set_shader_parameter("vein_color", light)
			m.set_shader_parameter("vein", 0.0 if inside else 1.0)
			m.set_shader_parameter("vein_energy", energy)
			m.set_shader_parameter("fold_shade", 0.18)
			m.set_shader_parameter("live_folds", 0.006)
			m.set_shader_parameter("grain", 0.06)
			_garment(_drape_soft(layer[0], 120, 0.030, 0.0, inside, INF, -INF, 2.0), m, 0.994 if inside else 1.0)
	# collerette : elle suit les épaules et s'arrête en pointes, l'épaule reste dégagée
	var yoke := [[0.066, 0.058, 0.074, 1.518], [0.110, 0.082, 0.096, 1.494], [0.160, 0.096, 0.106, 1.476],
		[0.200, 0.104, 0.114, 1.454], [0.232, 0.110, 0.122, 1.427], [0.250, 0.114, 0.130, 1.390]]
	for inside: bool in [false, true]:
		var m := _cape_mat(green.darkened(0.35) if inside else green.darkened(0.12), green.darkened(0.35) if inside else green.lightened(0.10), 1.40, 1.50)
		m.set_shader_parameter("sepal", Vector3(1.405, 0.052, 6.0))
		m.set_shader_parameter("vein_color", light)
		m.set_shader_parameter("vein", 0.0 if inside else 0.8)
		m.set_shader_parameter("vein_energy", energy * 0.6)
		m.set_shader_parameter("grain", 0.06)
		_garment(_drape_soft(yoke, 96, 0.010, 0.0, inside, INF, -INF, 1.4), m, 0.994 if inside else 1.0)
	# bourgeon lumineux à la naissance des pétales, visible de dos
	var bud := MeshInstance3D.new()
	bud.mesh = _sphere(0.017, 14)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = light
	bm.emission_enabled = true
	bm.emission = light
	bm.emission_energy_multiplier = energy * 1.6
	bud.material_override = bm
	bud.position = Vector3(0, 1.415, -0.128)
	bud.scale = Vector3(1.0, 1.25, 0.6)
	_torso.add_child(bud)

## Allure : la marche et la course ne diffèrent pas que par la vitesse. En marche, un pied touche toujours le sol
## et le corps est au plus haut quand la jambe d'appui est droite ; en course, il y a un temps de suspension,
## le corps est au plus bas à l'appui et au plus haut en l'air, le buste se penche, les coudes se plient.
var _run := 0.0   # 0 = marche, 1 = course

func animate(delta: float, speed: float) -> void:
	_clock += delta
	_run = lerpf(_run, smoothstep(2.2, 3.0, speed), 1.0 - exp(-6.0 * delta))
	var target := 0.0 if speed < 0.05 else lerpf(clampf(0.45 + 0.27 * speed, 0.0, 1.0), 1.0, _run)
	_motion = lerpf(_motion, target, 1.0 - exp(-8.0 * delta))
	_phase = fmod(_phase + delta * TAU * _cadence(speed), TAU)
	pose(_phase, _motion)

## Cycles par seconde (un cycle = deux pas) : environ 115 pas par minute en marche à 1,5 m/s,
## environ 170 en course à 4,5 m/s.
func _cadence(speed: float) -> float:
	var walk_hz := 0.96 * sqrt(maxf(speed, 0.0) / 1.5)
	var run_hz := 1.42 + 0.06 * (speed - 4.5)
	return lerpf(walk_hz, run_hz, _run)

## Pose figée à une vitesse donnée (pour les captures) : `phase` du pas en radians.
func pose_at(phase: float, speed: float) -> void:
	_run = smoothstep(2.2, 3.0, speed)
	pose(phase, 0.0 if speed < 0.05 else lerpf(clampf(0.45 + 0.27 * speed, 0.0, 1.0), 1.0, _run))

func pose(phase: float, amount: float) -> void:
	var a := minf(amount, 1.4)
	var r := _run * minf(a, 1.0)
	_aim.clear()
	_turn.clear()
	for s in [1, -1]:
		var sd := "_l" if s == 1 else "_r"
		var ph := phase + (0.0 if s == 1 else PI)
		var fwd := sin(ph)
		var air := pow(maxf(cos(ph), 0.0), 1.2)
		# marche : jambe presque tendue à l'appui, genou plié au passage
		var th_w := -a * (0.50 * fwd + 0.10 + 0.22 * air)
		var sh_w := a * (0.12 + 1.10 * air) + a * 0.18 * maxf(-fwd, 0.0)
		# course : genou monté devant, talon qui remonte derrière après la poussée, genou fléchi à l'appui
		var th_r := -(RUN_SWING * fwd + RUN_BIAS + 0.16 * air)
		var sh_r := RUN_KNEE + RUN_SINK * pow(maxf(-cos(ph + 0.2), 0.0), 3.0) + RUN_KICK * maxf(cos(ph + 0.25), 0.0)
		var th := lerpf(th_w, th_r, r)
		var sh := lerpf(sh_w, sh_r, r)
		var down := Vector3(0.035 * s, -1.0, 0.0).normalized()
		_aim[_sk.find_bone("thigh" + sd)] = Basis(Vector3.RIGHT, th) * down
		_aim[_sk.find_bone("calf" + sd)] = Basis(Vector3.RIGHT, th + sh) * down
		# cheville : le pied reste à plat pendant l'appui, et suit en partie le tibia quand il est en l'air
		var st := smoothstep(0.0, 0.5, -cos(ph))
		var lean := 0.07 * a
		# poussée : le talon se lève et la pointe du pied reste au sol ; à la pose, la pointe est un peu relevée
		var d := wrapf(ph - PI, -PI, PI)
		var push := smoothstep(0.15, 0.85, d) * (1.0 - smoothstep(0.9, 1.5, d)) * lerpf(0.22 * a, RUN_PUSH, r)
		var land := smoothstep(-1.2, -0.8, d) * (1.0 - smoothstep(-0.7, -0.3, d)) * 0.18 * r
		_turn[_sk.find_bone("foot" + sd)] = Basis(Vector3.RIGHT, -(th + sh) * lerpf(0.35, 0.90, st) - lean * st + push - land)
		var sw := -fwd
		var ar_w := -a * (0.46 * sw if sw > 0.0 else 0.20 * sw)
		var fo_w := -(0.09 + a * (0.41 + 0.40 * maxf(sw, 0.0)))
		# course : coudes pliés à angle droit, les mains montent devant la poitrine
		var ar_r := -(0.45 * sw if sw > 0.0 else 0.55 * sw)
		var fo_r := -(1.20 + 0.15 * sw)
		var ar := lerpf(ar_w, ar_r, r)
		var fo := lerpf(fo_w, fo_r, r)
		var arm_down := Vector3((0.07 + 0.04 * r) * s, -1.0, 0.02).normalized()
		_aim[_sk.find_bone("upperarm" + sd)] = Basis(Vector3.RIGHT, ar) * arm_down
		_aim[_sk.find_bone("lowerarm" + sd)] = Basis(Vector3.RIGHT, ar + fo) * Vector3((-0.02 - 0.10 * r) * s, -1.0, 0.0).normalized()
	var tw := lerpf(a, 1.4, r)
	_turn[_sk.find_bone("pelvis")] = Basis(Vector3.UP, 0.11 * tw * sin(phase))
	# en course le buste se penche à partir des hanches (les jambes restent sous le corps), la tête se redresse
	var bend := RUN_LEAN * r
	_turn[_sk.find_bone("spine_01")] = Basis(Vector3.UP, -0.20 * tw * sin(phase)) * Basis(Vector3.BACK, -0.018 * a * cos(phase)) * Basis(Vector3.RIGHT, bend)
	_turn[_sk.find_bone("head")] = Basis(Vector3.UP, (0.14 * a - 0.05 * tw) * sin(phase)) * Basis(Vector3.RIGHT, -0.05 * a - 0.55 * bend + 0.02 * a * cos(2.0 * phase))
	var up := pow(absf(cos(phase)), 0.8)
	var breath := sin(_clock * 1.7) * 0.004 * (1.0 - minf(a, 1.0))
	_body.position.x = 0.024 * a * cos(phase)
	_body.position.z = 0.020 * a * sin(2.0 * phase + 0.6)
	_body.rotation.x = 0.07 * a
	_body.rotation.z = 0.022 * a * cos(phase)
	var g := _apply_bones()
	# hauteur du corps : le pied le plus bas touche le sol (ni enfoncé, ni flottant) ; en course s'y ajoute
	# le temps de suspension, où les deux pieds quittent le sol
	var low := INF
	var stance := 0.0
	var y_stance := 0.0
	for k in 2:
		var leg := INF
		for id: int in _feet.keys().slice(k * 2, k * 2 + 2):
			leg = minf(leg, (_body.basis * ((g[id] as Transform3D).origin * SIZE)).y - float(_feet[id]))
		low = minf(low, leg)
		# poids d'appui de cette jambe : plein quand elle est sous le corps, nul quand elle a quitté le sol
		var d := absf(wrapf(phase + (0.0 if k == 0 else PI) - PI, -PI, PI))
		var w := 1.0 - smoothstep(RUN_STANCE, RUN_STANCE + 0.40, d)
		stance += w
		y_stance += w * -leg
	var y_w := lerpf(-0.075 * a * (1.0 - up) - 0.012 * a, -low, WALK_CONTACT)
	# course : à l'appui le corps est porté par la jambe au sol ; entre deux appuis il monte jusqu'au sommet du saut
	var y_r := lerpf(RUN_HOP, y_stance / maxf(stance, 0.001), minf(stance, 1.0))
	y_r = maxf(y_r, -low)
	_body.position.y = lerpf(y_w, y_r, r) + breath
	if _sprout != null:
		# la jeune pousse se balance : un peu toute seule, davantage à chaque pas
		_sprout.rotation = Vector3(-0.16 * a * sin(2.0 * phase + 0.6) - 0.25 * r, 0.0, 0.07 * sin(_clock * 1.4) + 0.10 * a * cos(phase))
	for m in _cape_mats:
		m.set_shader_parameter("motion", lerpf(0.55 * a, 1.15, r))
		m.set_shader_parameter("stride", phase)

var _feet := {}   # os des pieds (cheville, pointe) -> hauteur au repos

const WALK_CONTACT := 0.6
const RUN_SWING := 0.45   # balancement de la cuisse
const RUN_BIAS := 0.15    # cuisse portée vers l'avant
const RUN_KNEE := 0.26    # genou fléchi à la pose et à la poussée
const RUN_SINK := 0.40    # le genou amortit au milieu de l'appui
const RUN_KICK := 1.15    # talon qui remonte derrière
const RUN_PUSH := 0.50    # pointe du pied à la poussée
const RUN_LEAN := 0.16    # buste penché (en plus de la marche)
const RUN_HOP := 0.03     # hauteur du corps au sommet du saut (0 = debout)    # hauteur gagnée en suspension
const RUN_STANCE := 0.85  # demi-durée de l'appui, en phase du pas (plus petit = plus de temps en l'air)

## Recalcule les os du haut vers le bas : chaque os vise sa direction, ou reçoit sa rotation.
func _apply_bones() -> Dictionary:
	var g := {}
	for i in _order:
		var p := _sk.get_bone_parent(i)
		var pg: Transform3D = g[p] if p >= 0 else Transform3D()
		var t: Transform3D = pg * _sk.get_bone_rest(i)
		if _aim.has(i):
			var tip: Vector3 = t * _sk.get_bone_rest(_child[i]).origin
			var cur := (tip - t.origin).normalized()
			var want: Vector3 = _aim[i]
			if cur.distance_to(want) > 0.0001:
				t.basis = Basis(Quaternion(cur, want)) * t.basis
		elif _turn.has(i):
			t.basis = (_turn[i] as Basis) * t.basis
		elif _curl.has(i):
			t.basis = t.basis * (_curl[i] as Basis)
		g[i] = t
		_sk.set_bone_pose_rotation(i, (pg.affine_inverse() * t).basis.orthonormalized().get_rotation_quaternion())
	return g

## Cape souple : rangées lissées, plis qui s'ouvrent vers l'ourlet, bord du bas irrégulier, capuchon qui retombe.
func _soft_cape(_old_rows: Array, cloth: Color, gold: Color) -> void:
	# la cape suit le corps (mesuré sur le modèle) : elle descend le long des épaules avec 1 à 2 cm de jeu,
	# casse à la pointe de l'épaule, puis tombe presque droit en s'évasant un peu vers l'ourlet
	var rows := [[0.072, 0.052, 0.095, 1.502], [0.115, 0.070, 0.106, 1.490], [0.165, 0.086, 0.116, 1.476],
		[0.205, 0.096, 0.126, 1.458], [0.243, 0.104, 0.138, 1.432], [0.270, 0.112, 0.155, 1.390],
		[0.279, 0.115, 0.172, 1.315], [0.277, 0.119, 0.180, 1.200], [0.273, 0.136, 0.180, 1.050],
		[0.281, 0.166, 0.180, 0.900], [0.298, 0.197, 0.186, 0.740], [0.318, 0.220, 0.196, 0.580], [0.326, 0.228, 0.200, 0.520]]
	var outer := _cape_mat(cloth.darkened(0.25), cloth, 0.50, 1.45)
	var lining := _cape_mat(cloth.darkened(0.45))
	var band := _cape_mat(cloth.lightened(0.45))
	var braid := _cape_mat(gold.darkened(0.05))
	for m: ShaderMaterial in [outer, lining, band, braid]:
		m.set_shader_parameter("fold_shade", 0.26)
		m.set_shader_parameter("live_folds", 0.012)
		m.set_shader_parameter("grain", 0.10)
	# finitions : galon doré le long des bords, fleur brodée dans le dos, frise de losanges sur la bande claire
	outer.set_shader_parameter("trim_color", gold.darkened(0.05))
	outer.set_shader_parameter("edge_trim", 1.0)
	outer.set_shader_parameter("emblem_color", cloth.lightened(0.30))
	outer.set_shader_parameter("emblem", 0.85)
	band.set_shader_parameter("trim_color", cloth.darkened(0.10))
	band.set_shader_parameter("motif", 1.0)
	_garment(_drape_soft(rows, 150, FOLDS, GAP, false, INF, -INF, 1.4), outer, 1.0)
	_garment(_drape_soft(rows, 150, FOLDS, GAP, true, INF, -INF, 1.4), lining, 0.992)
	_garment(_drape_soft(rows, 150, FOLDS, GAP, false, 0.600, 0.512, 1.4), band, 1.012)
	_garment(_drape_soft(rows, 150, FOLDS, GAP, false, 0.655, 0.628, 1.4), braid, 1.014)
	var collar := [[0.070, 0.046, 0.095, 1.530], [0.105, 0.060, 0.106, 1.504], [0.150, 0.076, 0.114, 1.474]]
	_garment(_drape_soft(collar, 48, 0.012, 0.0), _mat(cloth.lightened(0.32)), 1.02)
	# capuchon : l'extérieur, et l'intérieur plus sombre que l'on voit par l'ouverture du haut
	for inside: bool in [false, true]:
		var hood := MeshInstance3D.new()
		hood.mesh = _hood_mesh(inside)
		hood.material_override = _mat(cloth.darkened(0.50), cloth.darkened(0.38), 1.27, 1.50) if inside else _mat(cloth.darkened(0.22), cloth.darkened(0.04), 1.27, 1.50)
		_torso.add_child(hood)

const FOLDS := 0.13

## Une rangée lissée : courbe qui passe par chaque rangée donnée (u = numéro de rangée, à virgule).
func _soft_row(rows: Array, u: float) -> Array:
	var n := rows.size()
	var j := clampi(int(floor(u)), 0, n - 2)
	var t := u - j
	var out := []
	for c in 4:
		var p0: float = rows[maxi(j - 1, 0)][c]
		var p1: float = rows[j][c]
		var p2: float = rows[j + 1][c]
		var p3: float = rows[mini(j + 2, n - 1)][c]
		out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	return out

## Les plis en travers du tissu (s de 0 à 1 d'un bord à l'autre) : plusieurs largeurs mêlées, jamais régulières.
## Chaque pli est un tube arrondi vers l'extérieur, séparé du suivant par un creux étroit ; leur largeur varie,
## et ils ne tombent pas tout à fait droit (léger décalage avec la hauteur).
func _fold(s: float, low: float = 0.0) -> float:
	var x := s + 0.030 * sin(TAU * 1.7 * s + 1.0) + 0.010 * sin(low * 5.0 + s * 9.0)
	var tube := 2.0 * pow(absf(sin(PI * 6.5 * x + 0.3)), 0.75) - 1.0
	return 0.68 * tube + 0.20 * sin(TAU * 10.0 * x + 2.1) + 0.16 * sin(TAU * 3.0 * x - 1.0)

## `boxy` rend la coupe moins ronde sous le cou : le tissu épouse le carré des épaules au lieu de faire une cloche.
func _drape_soft(rows: Array, segments: int, folds: float, gap: float, flip: bool = false, y_from: float = INF, y_to: float = -INF, boxy: float = 0.0) -> ArrayMesh:
	var us := PackedFloat32Array()
	var last := rows.size() - 1.0
	if y_from == INF:
		for k in int(last) * 5 + 1:
			us.append(k / 5.0)
	else:
		# bande entre deux hauteurs : on cherche les rangées (à virgule) qui y correspondent
		var ends := []
		for target: float in [y_from, y_to]:
			var lo := 0.0
			var hi := last
			for _i in 24:
				var mid := (lo + hi) * 0.5
				if float(_soft_row(rows, mid)[3]) > target:
					lo = mid
				else:
					hi = mid
			ends.append(hi)
		for k in 5:
			us.append(lerpf(ends[0], ends[1], k / 4.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var cols := segments + 1
	for j in us.size():
		var r := _soft_row(rows, us[j])
		var py: float = r[3]
		if y_from != INF and j == us.size() - 1:
			py = minf(py, y_to)
		var low: float = clampf((1.47 - py) / 0.97, 0.0, 1.0)
		var g: float = gap * pow(low, 0.6)
		var open: float = 0.12 + 0.88 * pow(low, 0.85)
		for i in cols:
			var s := float(i) / segments
			var a := PI + g + (TAU - 2.0 * g) * s
			var c := -cos(a)
			var depth: float = r[2] if c > 0.0 else r[1]
			var f := _fold(s, low) * open
			var n: float = 2.0 + boxy * smoothstep(1.495, 1.40, py)
			var k: float = (1.0 + folds * f) / pow(pow(absf(cos(a)), n) + pow(absf(sin(a)), n), 1.0 / n)
			# l'ourlet n'est pas droit : il remonte et redescend d'un pli à l'autre
			var y: float = py - low * low * (0.05 * (0.5 + 0.5 * cos(a)) + 0.020 * sin(TAU * 2.3 * s + 1.3) + 0.011 * sin(TAU * 5.1 * s + 0.4))
			st.set_uv(Vector2(s, float(j) / maxf(1.0, us.size() - 1.0)))
			st.set_color(Color(0.5 + 0.5 * clampf(f, -1.0, 1.0), 0.0, 0.0))
			st.add_vertex(Vector3(sin(a) * float(r[0]) * k, y, c * depth * k))
	for j in us.size() - 1:
		for i in segments:
			var a0 := j * cols + i
			var a1 := a0 + 1
			var b0 := a0 + cols
			var b1 := a1 + cols
			if flip:
				st.add_index(a0); st.add_index(a1); st.add_index(b0)
				st.add_index(a1); st.add_index(b1); st.add_index(b0)
			else:
				st.add_index(a0); st.add_index(b0); st.add_index(a1)
				st.add_index(a1); st.add_index(b0); st.add_index(b1)
	st.generate_normals()
	return st.commit()

## Capuchon qui retombe dans le dos : une poche de tissu en goutte, avec quelques plis.
func _hood_mesh(inside: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := 16
	var seg := 28
	for j in rings + 1:
		var t := float(j) / rings
		var bulge := pow(sin(PI * pow(t, 0.62)), 0.85)
		var rim := (1.0 - t) * (1.0 - t)
		var w := 0.012 + 0.085 * rim + 0.125 * bulge
		var d := 0.008 + 0.040 * rim + 0.055 * bulge
		if inside:
			w -= 0.006
			d -= 0.006
		var cy := 1.482 - 0.235 * t
		var cz := -(0.078 + 0.050 * sin(PI * pow(t, 0.8)))
		for i in seg + 1:
			var b := TAU * i / seg
			var k := 1.0 + 0.13 * sin(3.0 * b + 5.0 * t + 0.4) * sin(PI * t) + 0.05 * sin(5.0 * b - 3.0 * t) * t
			st.add_vertex(Vector3(cos(b) * w * k, cy + 0.012 * sin(2.0 * b + 1.0) * sin(PI * t), cz - sin(b) * d * k))
	for j in rings:
		for i in seg:
			var a0 := j * (seg + 1) + i
			var a1 := a0 + 1
			var b0 := a0 + seg + 1
			var b1 := a1 + seg + 1
			if inside:
				st.add_index(a0); st.add_index(b0); st.add_index(a1)
				st.add_index(a1); st.add_index(b0); st.add_index(b1)
			else:
				st.add_index(a0); st.add_index(a1); st.add_index(b0)
				st.add_index(a1); st.add_index(b1); st.add_index(b0)
	st.generate_normals()
	return st.commit()

## Petite sacoche de cuir pendue à la ceinture, sur la hanche gauche (elle suit le bassin).
func _pouch(belt: PackedVector3Array, leather: Color, gold: Color) -> void:
	# la ceinture à l'endroit de la sacoche : points de devant, autour de la hanche gauche
	var px := 0.105
	var top := -INF
	var front := -INF
	for v in belt:
		if absf(v.x - px) < 0.03 and v.z > 0.08 and v.y < 1.1:
			top = maxf(top, v.y)
			front = maxf(front, v.z)
	if top == -INF:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "pelvis"
	_sk.add_child(att)
	var holder := Node3D.new()
	holder.transform = _sk.get_bone_global_rest(_sk.find_bone("pelvis")).affine_inverse()
	att.add_child(holder)
	var bag := _node(holder, Vector3(px, top - 0.085, front + 0.022))
	bag.basis = Basis(Vector3.UP, 0.42)
	_part(bag, _sphere(0.05, 16), leather.lightened(0.10), Vector3.ZERO, Vector3(0.95, 1.05, 0.50))
	_part(bag, _sphere(0.05, 16), leather.darkened(0.18), Vector3(0, 0.022, 0.006), Vector3(1.0, 0.62, 0.50))
	_part(bag, _sphere(0.008, 10), gold, Vector3(0, -0.004, 0.030), Vector3(1.0, 1.0, 0.6))
	for sx: float in [-0.024, 0.024]:
		_part(bag, _sphere(0.012, 8), leather.darkened(0.18), Vector3(sx, 0.050, -0.004), Vector3(0.55, 1.7, 0.35))

## Cape en rangées elliptiques : [demi-largeur, profondeur dos, profondeur devant, hauteur].
## `gap` ouvre le devant de plus en plus vers le bas, `wave` fait onduler l'ourlet.
func _drape(rows: Array, segments: int, wave: float, gap: float, flip: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var cols := segments + 1
	for j in rows.size():
		var py: float = rows[j][3]
		var low: float = clampf((1.47 - py) / 0.97, 0.0, 1.0)
		var g: float = gap * pow(low, 0.6)
		for i in cols:
			var a := PI + g + (TAU - 2.0 * g) * i / segments
			st.set_uv(Vector2(float(i) / segments, float(j) / maxf(1.0, rows.size() - 1.0)))
			var c := -cos(a)
			var depth: float = rows[j][2] if c > 0.0 else rows[j][1]
			var k: float = 1.0 + wave * low * low * sin(a * 5.0 + 0.6)
			var y: float = py - low * low * 0.05 * (0.5 + 0.5 * cos(a))
			st.add_vertex(Vector3(sin(a) * float(rows[j][0]) * k, y, c * depth * k))
	for j in rows.size() - 1:
		for i in segments:
			var a0 := j * cols + i
			var a1 := a0 + 1
			var b0 := a0 + cols
			var b1 := a1 + cols
			if flip:
				st.add_index(a0); st.add_index(a1); st.add_index(b0)
				st.add_index(a1); st.add_index(b1); st.add_index(b0)
			else:
				st.add_index(a0); st.add_index(b0); st.add_index(a1)
				st.add_index(a1); st.add_index(b0); st.add_index(b1)
	st.generate_normals()
	return st.commit()

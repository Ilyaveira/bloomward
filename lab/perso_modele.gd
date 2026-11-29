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

func setup(solid_fn: Callable, cloth: Color) -> void:
	_solid = solid_fn
	_body = _node(self, Vector3.ZERO)
	var scene: Node3D = (load(model_path) as PackedScene).instantiate()
	scene.scale = Vector3.ONE * SIZE
	_body.add_child(scene)
	_sk = scene.find_children("*", "Skeleton3D", true, false)[0]
	var skin := Color(0.90, 0.72, 0.58)
	var linen := Color(0.88, 0.84, 0.74)
	var leather := Color(0.40, 0.27, 0.19)
	var hair := Color(0.26, 0.18, 0.14)
	var colors := {
		"peau": skin, "levres": skin.lerp(Color(0.78, 0.42, 0.40), 0.10), "sourcils": hair.lightened(0.08),
		"bottes": leather, "chemise": linen.darkened(0.06), "pantalon": Color(0.22, 0.25, 0.33),
		"tunique": linen, "cheveux": hair, "ceinture": leather.darkened(0.12), "iris": Color(0.20, 0.14, 0.12), "oeil": Color(0.93, 0.92, 0.90), "lisere": cloth.darkened(0.08),
	}
	if model_path == MODEL_PACKS:
		colors["chemise"] = Color(0.37, 0.43, 0.53)
		colors["oeil"] = Color(0.88, 0.87, 0.85)
		colors["iris"] = Color(0.46, 0.33, 0.17)
		colors["iris_bord"] = Color(0.24, 0.16, 0.10)
		colors["pupille"] = Color(0.05, 0.04, 0.05)
		colors["reflet"] = Color(1.0, 1.0, 1.0)
		colors["cils"] = hair.darkened(0.35)
		colors["ongles"] = skin.lightened(0.18)
		colors["levres"] = skin.lerp(Color(0.80, 0.42, 0.40), 0.16)
	var fine := model_path == MODEL_PACKS
	var belt := PackedVector3Array()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		# les habits des packs gardent le relief de leur texture d'origine (galons, coutures, lanières)
		var names: Array = []
		for i in mi.mesh.get_surface_count():
			names.append(mi.mesh.surface_get_material(i).resource_name)
		var sheet := ""
		for key in ["tunique", "pantalon", "bottes"]:
			if model_path == MODEL_PACKS and names.has(key):
				sheet = key
		for i in mi.mesh.get_surface_count():
			var m := _mat(colors.get(names[i], Color.MAGENTA))
			if fine and names[i] == "cheveux":
				# cheveux en dégradé : racines plus sombres, mèches du dessus éclaircies par la lumière
				m = _mat(hair.darkened(0.22), hair.lightened(0.16), 1.50, 1.70)
			if sheet != "":
				m.shader = DETAIL_SHADER
				m.set_shader_parameter("detail_tex", load(DETAIL_DIR % sheet))
				m.set_shader_parameter("detail_amount", 1.0)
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
	_sk.set_bone_pose_scale(_sk.find_bone("head"), Vector3.ONE * (1.08 if model_path == MODEL_PACKS else 1.13))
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
	if fine:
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
	_part(holder, _sphere(0.022, 12), gold, Vector3(0, 1.488, 0.108), Vector3(1.0, 1.0, 0.45))
	pose(0.0, 0.0)

func pose(phase: float, amount: float) -> void:
	var a := minf(amount, 1.4)
	_aim.clear()
	_turn.clear()
	for s in [1, -1]:
		var sd := "_l" if s == 1 else "_r"
		var ph := phase + (0.0 if s == 1 else PI)
		var fwd := sin(ph)
		var air := pow(maxf(cos(ph), 0.0), 1.2)
		var th := -a * (0.50 * fwd + 0.10 + 0.22 * air)
		var sh := a * (0.12 + 1.10 * air) + a * 0.18 * maxf(-fwd, 0.0)
		var down := Vector3(0.035 * s, -1.0, 0.0).normalized()
		_aim[_sk.find_bone("thigh" + sd)] = Basis(Vector3.RIGHT, th) * down
		_aim[_sk.find_bone("calf" + sd)] = Basis(Vector3.RIGHT, th + sh) * down
		var sw := -fwd
		var ar := -a * (0.46 * sw if sw > 0.0 else 0.20 * sw)
		var fo := -(0.09 + a * (0.41 + 0.40 * maxf(sw, 0.0)))
		var arm_down := Vector3(0.07 * s, -1.0, 0.02).normalized()
		_aim[_sk.find_bone("upperarm" + sd)] = Basis(Vector3.RIGHT, ar) * arm_down
		_aim[_sk.find_bone("lowerarm" + sd)] = Basis(Vector3.RIGHT, ar + fo) * Vector3(-0.02 * s, -1.0, 0.0).normalized()
	_turn[_sk.find_bone("pelvis")] = Basis(Vector3.UP, 0.11 * a * sin(phase))
	_turn[_sk.find_bone("spine_01")] = Basis(Vector3.UP, -0.20 * a * sin(phase)) * Basis(Vector3.BACK, -0.018 * a * cos(phase))
	_turn[_sk.find_bone("head")] = Basis(Vector3.UP, 0.14 * a * sin(phase)) * Basis(Vector3.RIGHT, -0.05 * a + 0.02 * a * cos(2.0 * phase))
	var up := pow(absf(cos(phase)), 0.8)
	var breath := sin(_clock * 1.7) * 0.004 * (1.0 - minf(a, 1.0))
	_body.position.y = -0.075 * a * (1.0 - up) - 0.012 * a + breath
	_body.position.x = 0.024 * a * cos(phase)
	_body.position.z = 0.020 * a * sin(2.0 * phase + 0.6)
	_body.rotation.x = 0.07 * a
	_body.rotation.z = 0.022 * a * cos(phase)
	_apply_bones()
	for m in _cape_mats:
		m.set_shader_parameter("motion", a)
		m.set_shader_parameter("stride", phase)

## Recalcule les os du haut vers le bas : chaque os vise sa direction, ou reçoit sa rotation.
func _apply_bones() -> void:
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

extends SceneTree
# Enveloppe du corps habillé EN POSE (bras baissés), pour ajuster un habit ou une cape fabriqués par code.
# Le modèle au repos a les bras écartés : mesurer au repos donne des épaules fausses.
# Usage : godot --headless -s tools/perso/mesure_corps.gd [-- --perso 1|2] [--fiche nom]
# Unités : celles du personnage dans la scène (maillage x SIZE). x = largeur, y = hauteur, z = avant (+) / dos (-).
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var which := int(args[args.find("--perso") + 1]) if args.has("--perso") else 2
	var p: Node3D = load("res://lab/perso_modele.gd").new()
	p.model_path = p.MODEL_PACKS if which == 2 else p.MODEL
	if args.has("--fiche"):
		p.fiche = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/mpfb/%s.json" % args[args.find("--fiche") + 1]))
	root.add_child(p)
	p.setup(func(_c, _t, _l, _h): return ShaderMaterial.new(), Color.RED)
	var sk: Skeleton3D = p._sk
	p.pose(0.0, 0.0)
	# En headless, get_bone_global_pose reste au repos : on enchaîne les os à la main.
	var gp := {}
	for i in p._order:
		var par := sk.get_bone_parent(i)
		gp[i] = ((gp[par] as Transform3D) if par >= 0 else Transform3D()) * sk.get_bone_pose(i)
	var pts := PackedVector3Array()
	for mi: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null:
			continue
		var xf := []
		for b in mi.skin.get_bind_count():
			var bi := mi.skin.get_bind_bone(b)
			if bi < 0:
				bi = sk.find_bone(mi.skin.get_bind_name(b))
			xf.append((gp[bi] as Transform3D) * mi.skin.get_bind_pose(b))
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(si).resource_name == "cheveux":
				continue
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in vs.size():
				var o := Vector3.ZERO
				for k in per:
					var w := ws[i * per + k]
					if w > 0.0:
						o += (xf[bs[i * per + k]] as Transform3D) * vs[i] * w
				pts.append(o * p.SIZE)
	print("points mesurés : ", pts.size())
	print("-- dessus des épaules : hauteur maximale selon l'écart au milieu |x|")
	for xi in 14:
		var x := 0.05 + 0.02 * xi
		var top := -INF
		for v in pts:
			if absf(absf(v.x) - x) < 0.01 and v.y < 1.52:
				top = maxf(top, v.y)
		print("x %.2f  y %.3f" % [x, top])
	print("-- par hauteur : demi-largeur, dos et devant du tronc (|x|<0.22), devant et dos des bras (|x|>0.18)")
	for y in [1.46, 1.43, 1.40, 1.36, 1.32, 1.26, 1.20, 1.10, 1.00, 0.90, 0.80, 0.70, 0.60, 0.45, 0.30, 0.15]:
		var w := 0.0; var zb := INF; var zf := -INF; var zs := -INF; var zsb := INF
		for v in pts:
			if absf(v.y - y) < 0.012:
				w = maxf(w, absf(v.x))
				if absf(v.x) < 0.22:
					zb = minf(zb, v.z); zf = maxf(zf, v.z)
				if absf(v.x) > 0.18:
					zs = maxf(zs, v.z); zsb = minf(zsb, v.z)
		print("y %.2f  larg %.3f  dos %.3f  devant %.3f  bras devant %.3f  bras dos %.3f" % [y, w, zb, zf, zs, zsb])
	quit()

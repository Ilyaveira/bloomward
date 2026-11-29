extends SceneTree
# Contrôle chiffré de la démarche : part du pas où le pied gauche touche le sol, part de suspension (aucun pied au sol),
# et point le plus bas atteint par un pied (négatif = pied enfoncé dans le sol, à corriger).
# Repères obtenus le 29/11/2026 : marche 1,5 m/s = 0 % de suspension, pied d'appui à +/- 0,6 cm ;
# course 4,5 m/s = appui environ 31 %, suspension environ 36 %, point le plus bas -0,3 cm.
# Usage : godot --headless -s tools/perso/mesure_appuis.gd [-- --perso 1|2] [--fiche nom] [--vitesses 1.5,4.5]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var which := int(args[args.find("--perso") + 1]) if args.has("--perso") else 2
	var speeds := [1.5, 4.5]
	if args.has("--vitesses"):
		speeds = []
		for s in args[args.find("--vitesses") + 1].split(","):
			speeds.append(float(s))
	var p: Node3D = load("res://lab/perso_modele.gd").new()
	p.model_path = p.MODEL_PACKS if which == 2 else p.MODEL
	if args.has("--fiche"):
		p.fiche = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/mpfb/%s.json" % args[args.find("--fiche") + 1]))
	root.add_child(p)
	p.setup(func(_c, _t, _l, _h): return ShaderMaterial.new(), Color.RED)
	var sk: Skeleton3D = p._sk
	var ids := [sk.find_bone("foot_l"), sk.find_bone("ball_l"), sk.find_bone("foot_r"), sk.find_bone("ball_r")]
	var base := []
	for speed in [0.0] + speeds:
		var contact := 0
		var flight := 0
		var lo := INF
		var N := 72
		for k in (1 if speed == 0.0 else N):
			p.pose_at(TAU * k / float(N), speed)
			var gp := {}
			for i in p._order:
				var par := sk.get_bone_parent(i)
				gp[i] = ((gp[par] as Transform3D) if par >= 0 else Transform3D()) * sk.get_bone_pose(i)
			var body: Transform3D = p._body.transform
			var ys := []
			for j in 4:
				ys.append((body * ((gp[ids[j]] as Transform3D).origin * p.SIZE)).y)
			if speed == 0.0:
				base = ys
				continue
			var l := minf(ys[0] - base[0], ys[1] - base[1])
			var r := minf(ys[2] - base[2], ys[3] - base[3])
			lo = minf(lo, minf(l, r))
			if l < 0.02:
				contact += 1
			if l > 0.02 and r > 0.02:
				flight += 1
		if speed > 0.0:
			print("vitesse %.1f m/s : appui gauche %d %%, suspension %d %%, point le plus bas %+.3f m" % [speed, contact * 100 / N, flight * 100 / N, lo])
	quit()

// Cape : même teinte que les objets, avec un tissu qui ondule et se soulève à la marche.
shader_type spatial;
render_mode cull_back;
uniform vec3 color : source_color = vec3(0.8);
uniform vec3 color_top : source_color = vec3(0.8);
uniform float grad_low = 0.0;
uniform float grad_high = 1.0;
uniform vec3 moss : source_color = vec3(0.4, 0.6, 0.3);
uniform float moss_amount = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float brush = 0.0;
uniform float motion = 0.0;
uniform float stride = 0.0;
uniform float motion_scale = 1.0;   // pièces plus raides que la cape : elles se soulèvent moins
// finitions : galon le long des bords de devant, frise de losanges sur la bande d'ourlet
uniform vec3 trim_color : source_color = vec3(0.86, 0.68, 0.32);
uniform float edge_trim = 0.0;
uniform float motif = 0.0;
uniform float motif_count = 20.0;
// broderie ton sur ton au milieu du dos : une fleur à cinq pétales
uniform vec3 emblem_color : source_color = vec3(1.0, 0.8, 0.7);
uniform float emblem = 0.0;
// matière : creux des plis un peu plus sombres (couleur de sommet), grain léger du tissu
uniform float fold_shade = 0.0;
uniform float grain = 0.0;
// plis vivants : ils respirent au vent et se déplacent un peu à chaque pas
uniform float live_folds = 0.0;
// pétale : le tissu est découpé en forme de pétale dans le dos, avec des nervures qui luisent doucement.
// petal_shape = (centre en x, demi-largeur, hauteur du haut, hauteur de la pointe) ; demi-largeur 0 = pas de découpe
uniform vec4 petal_shape = vec4(0.0);
uniform float petal_pair = 0.0;      // 1 : deux pétales symétriques, de part et d'autre du milieu
uniform float petal_bulge = 0.0;     // bombé du pétale : son milieu ressort, ses bords rentrent (en mètres)
uniform vec3 vein_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float vein = 0.0;
uniform float vein_energy = 1.2;
// feuilles de saule : le tissu est découpé en longues feuilles étroites qui bougent chacune à leur rythme.
// strands = (nombre, écart entre deux feuilles, demi-largeur, hauteur du haut) ; strand_tip = hauteur de la plus longue pointe
uniform vec4 strands = vec4(0.0);
uniform float strand_tip = 0.7;
// collerette : bord du bas découpé en pointes autour du cou (sepal = hauteur des pointes, amplitude, nombre)
uniform vec3 sepal = vec3(0.0);
varying float ly;
varying vec3 lp;
void vertex() {
	float mo = motion * motion_scale;
	ly = VERTEX.y;
	lp = VERTEX;
	if (petal_bulge > 0.0 && VERTEX.z < 0.0) {
		float sx = petal_pair > 0.5 ? sign(VERTEX.x) : 1.0;
		float q = clamp(((petal_pair > 0.5 ? abs(VERTEX.x) : VERTEX.x) - petal_shape.x) / petal_shape.y, -1.0, 1.0);
		float tt = clamp((petal_shape.z - VERTEX.y) / (petal_shape.z - petal_shape.w), 0.0, 1.0);
		float amt = smoothstep(0.0, 0.18, tt);
		VERTEX.z -= petal_bulge * (1.0 - q * q) * amt;
		NORMAL = normalize(NORMAL + vec3(sx * q * 0.75 * amt, 0.0, 0.0) * sign(-NORMAL.z));
	}
	float w = clamp((1.47 - VERTEX.y) / 0.97, 0.0, 1.0);
	w *= w;
	if (strands.x > 0.0) {
		// chaque feuille a son propre balancement, en plus du mouvement d'ensemble
		float id = floor(VERTEX.x / strands.y + 0.5 * strands.x);
		float ph = id * 2.399;
		VERTEX.z -= w * (0.030 * sin(TIME * 1.6 + ph) + mo * 0.09 * sin(stride * 2.0 + ph));
		VERTEX.x += w * (0.018 * sin(TIME * 1.1 + ph * 1.7) + mo * 0.03 * sin(stride + ph));
	}
	float back = smoothstep(-0.05, 0.22, -VERTEX.z);
	float side = VERTEX.x;
	if (live_folds > 0.0) {
		vec2 rad = normalize(VERTEX.xz + vec2(0.0001));
		float mv = sin(UV.x * 41.0 + stride * 2.0 + 0.7) * mo + 0.35 * sin(UV.x * 23.0 + TIME * 1.1);
		VERTEX.xz += rad * w * live_folds * mv;
	}
	VERTEX.z -= w * (mo * 0.20 * (0.35 + 0.65 * back) + sin(TIME * 2.3 + side * 7.0) * 0.012 * (1.0 + mo * 2.5));
	// la cape se soulève un peu derrière et retombe à chaque pas
	VERTEX.y += w * mo * (0.06 * back + 0.028 * sin(2.0 * stride - 0.8));
	VERTEX.z -= w * mo * 0.05 * back * sin(2.0 * stride - 1.3);
	VERTEX.x += w * sin(TIME * 1.7 + ly * 5.0 + stride) * 0.010 * (1.0 + mo * 3.0);
	VERTEX.x *= 1.0 + w * mo * 0.06 * sin(stride * 2.0 + side * 3.0);
}
void fragment() {
	vec3 c = mix(color, color_top, smoothstep(grad_low, grad_high, ly));
	float glow = 0.0;
	if (sepal.z > 0.0) {
		float ang = atan(lp.x, -lp.z);
		float hem = sepal.x + sepal.y * pow(abs(sin(ang * sepal.z * 0.5)), 0.8);
		if (lp.y < hem) {
			discard;
		}
		// liseré clair le long du bord découpé
		float aa = fwidth(lp.y);
		c = mix(c, vein_color, (1.0 - smoothstep(0.006, 0.006 + aa, lp.y - hem)) * vein);
	}
	if (strands.x > 0.0) {
		float u = lp.x / strands.y + 0.5 * strands.x;
		float id = floor(u);
		float px = (fract(u) - 0.5) * strands.y;
		float mid_id = 0.5 * (strands.x - 1.0);
		float rnd = fract(sin(id * 12.9898 + 4.1) * 43758.5453);
		// la feuille du milieu est la plus longue, les autres raccourcissent vers les côtés
		float tip = strand_tip + 0.11 * abs(id - mid_id) + 0.09 * rnd;
		float t = clamp((strands.w - lp.y) / (strands.w - tip), 0.0, 1.0);
		// feuille longue : une tige fine en haut, la plus grande largeur vers le milieu, une pointe effilée
		float wd = strands.z * (0.16 + 0.84 * smoothstep(0.02, 0.42, t)) * pow(max(1.0 - pow(t, 2.2), 0.0), 0.75);
		float edge = wd - abs(px);
		if (lp.z > 0.02 || id < 0.0 || id >= strands.x || lp.y < tip || edge < 0.0) {
			discard;
		}
		float aa = fwidth(px) * 1.2;
		float mid = (1.0 - smoothstep(0.0014, 0.0014 + aa, abs(px))) * 0.9;
		float rim = (1.0 - smoothstep(0.002, 0.002 + aa, edge)) * 0.35;
		float q = abs(px) / max(wd, 0.001);
		float sv = abs(fract((strands.w - lp.y) * 16.0 - q * 0.8) - 0.5);
		float side = (1.0 - smoothstep(0.03, 0.03 + fwidth(sv) * 1.5, sv)) * smoothstep(0.003, 0.010, abs(px)) * (1.0 - smoothstep(0.5, 0.9, q)) * 0.22;
		glow = max(max(mid, rim), side) * (0.3 + 0.7 * smoothstep(0.0, 0.3, t)) * vein;
		c = mix(c, color, 0.25 * rnd);
		c *= 1.0 - 0.12 * smoothstep(0.012, 0.0, edge);
	}
	if (petal_shape.y > 0.0) {
		float px = (petal_pair > 0.5 ? abs(lp.x) : lp.x) - petal_shape.x;
		float t = clamp((petal_shape.z - lp.y) / (petal_shape.z - petal_shape.w), 0.0, 1.0);
		// large en haut, il s'arrondit puis finit en pointe
		float wd = petal_shape.y * pow(max(1.0 - pow(t, 2.4), 0.0), 0.62) * (0.78 + 0.22 * smoothstep(0.0, 0.30, t));
		float edge = wd - abs(px);
		if (lp.z > 0.02 || lp.y < petal_shape.w || edge < 0.0) {
			discard;
		}
		float aa = fwidth(px) * 1.2;
		// nervure du milieu, nervures qui partent vers le bord en descendant, bord plus clair
		float mid = (1.0 - smoothstep(0.0016, 0.0016 + aa, abs(px))) * 0.9;
		// les nervures de côté se courbent vers la pointe et s'effacent avant le bord
		float q = abs(px) / max(wd, 0.001);
		float v = abs(fract((petal_shape.z - lp.y) * 13.0 - pow(q, 0.8) * 0.9 - 0.25 * q * q) - 0.5);
		float side = (1.0 - smoothstep(0.022, 0.022 + fwidth(v) * 1.5, v)) * smoothstep(0.003, 0.015, abs(px)) * (1.0 - smoothstep(0.55, 0.92, q)) * 0.38;
		float rim = (1.0 - smoothstep(0.003, 0.003 + aa, edge)) * 0.5;
		glow = max(max(mid, side), rim) * (0.25 + 0.75 * smoothstep(0.0, 0.25, t)) * vein;
		c *= 1.0 - 0.10 * smoothstep(0.03, 0.0, edge);
	}
	if (edge_trim > 0.0) {
		float e = min(UV.x, 1.0 - UV.x);
		float aa = fwidth(e);
		float line = smoothstep(0.007 - aa, 0.007 + aa, e) * (1.0 - smoothstep(0.020 - aa, 0.020 + aa, e));
		c = mix(c, trim_color, line * edge_trim);
	}
	if (motif > 0.0) {
		float u = fract(UV.x * motif_count) - 0.5;
		float d = abs(u) * 2.8 + abs(UV.y - 0.5) * 3.9;
		float aa = fwidth(d);
		c = mix(c, trim_color, (1.0 - smoothstep(1.0 - aa, 1.0 + aa, d)) * motif);
		float dot_d = length(vec2((abs(u) - 0.5) * 2.8, (UV.y - 0.5) * 9.0));
		c = mix(c, trim_color, (1.0 - smoothstep(0.30 - aa, 0.30 + aa, dot_d)) * motif);
	}
	if (emblem > 0.0 && lp.z < 0.0) {
		vec2 p = vec2(lp.x, lp.y - 1.07);
		float r = length(p) / 0.078;
		float petal = 0.40 + 0.60 * pow(abs(cos(atan(p.x, p.y) * 2.5)), 0.7);
		float aa = fwidth(r);
		float thread = 1.0 - smoothstep(0.055, 0.055 + aa, abs(r - petal));
		thread = max(thread, 1.0 - smoothstep(0.15, 0.15 + aa, r));
		thread = max(thread, 1.0 - smoothstep(0.030, 0.030 + aa, abs(r - 1.24)));
		c = mix(c, emblem_color, thread * emblem);
	}
	if (fold_shade > 0.0) {
		c *= 1.0 + (COLOR.r - 0.5) * 2.0 * fold_shade;
	}
	if (grain > 0.0) {
		c *= 1.0 + (texture(noise_tex, UV * vec2(7.0, 3.0)).r - 0.5) * grain;
	}
	ALBEDO = mix(c, vein_color, glow * 0.7);
	EMISSION = vein_color * glow * vein_energy * (0.8 + 0.2 * sin(TIME * 1.1 + ly * 4.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
#include "light.gdshaderinc"

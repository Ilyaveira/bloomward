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
varying float ly;
varying vec3 lp;
void vertex() {
	ly = VERTEX.y;
	lp = VERTEX;
	float w = clamp((1.47 - VERTEX.y) / 0.97, 0.0, 1.0);
	w *= w;
	float back = smoothstep(-0.05, 0.22, -VERTEX.z);
	float side = VERTEX.x;
	if (live_folds > 0.0) {
		vec2 rad = normalize(VERTEX.xz + vec2(0.0001));
		float mv = sin(UV.x * 41.0 + stride * 2.0 + 0.7) * motion + 0.35 * sin(UV.x * 23.0 + TIME * 1.1);
		VERTEX.xz += rad * w * live_folds * mv;
	}
	VERTEX.z -= w * (motion * 0.20 * (0.35 + 0.65 * back) + sin(TIME * 2.3 + side * 7.0) * 0.012 * (1.0 + motion * 2.5));
	// la cape se soulève un peu derrière et retombe à chaque pas
	VERTEX.y += w * motion * (0.06 * back + 0.028 * sin(2.0 * stride - 0.8));
	VERTEX.z -= w * motion * 0.05 * back * sin(2.0 * stride - 1.3);
	VERTEX.x += w * sin(TIME * 1.7 + ly * 5.0 + stride) * 0.010 * (1.0 + motion * 3.0);
	VERTEX.x *= 1.0 + w * motion * 0.06 * sin(stride * 2.0 + side * 3.0);
}
void fragment() {
	vec3 c = mix(color, color_top, smoothstep(grad_low, grad_high, ly));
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
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
#include "light.gdshaderinc"

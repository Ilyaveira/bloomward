// Habits du personnage modelé : aplat de couleur maison, modulé par une carte de détail en niveaux de gris
// (rouge = relief local, 0,5 neutre ; vert = zone d'une seconde teinte, par exemple le gilet).
shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color = vec3(0.8);
uniform vec3 color_top : source_color = vec3(0.8);
uniform float grad_low = 0.0;
uniform float grad_high = 1.0;
uniform vec3 moss : source_color = vec3(0.4, 0.6, 0.3);
uniform float moss_amount = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float brush = 0.0;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 color_zone : source_color = vec3(0.8);
uniform float zone_amount = 0.0;
uniform float detail_amount = 1.0;
// zones d'une fiche de personnage : bleu = lignes (bandes, ceinture), vert et bleu ensemble = lumières intégrées
uniform vec3 color_line : source_color = vec3(0.8);
uniform float line_amount = 0.0;
uniform vec3 color_light : source_color = vec3(0.6, 1.0, 0.9);
uniform float light_amount = 0.0;
uniform float light_energy = 2.0;
// usure (tools/perso/usure.py) : rouge = terre, vert = pièce cousue, bleu = fil, vert et bleu = lumière éteinte
uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wear_amount = 0.0;
uniform vec3 color_dirt : source_color = vec3(0.50, 0.44, 0.30);
uniform vec3 color_patch : source_color = vec3(0.80, 0.50, 0.40);
uniform vec3 color_thread : source_color = vec3(0.30, 0.24, 0.18);
uniform float fade = 0.0;            // teintes passées : panneaux et lignes tirent vers la couleur du fond, un peu inégalement
uniform float lights_awake = 0.0;    // 0 : les lumières éteintes de la carte le restent ; 1 : toutes rallumées
void fragment() {
	vec3 d = texture(detail_tex, UV).rgb;
	vec3 w = texture(wear_tex, UV).rgb * step(0.001, wear_amount);
	float dead = min(w.g, w.b);
	float patch = w.g - dead;
	float thread = w.b - dead;
	float asleep = dead * (1.0 - lights_awake);
	float glow = min(d.g, d.b) * light_amount;
	float lit = glow * (1.0 - asleep);
	float zone = (d.g - min(d.g, d.b) * step(0.001, line_amount + light_amount)) * zone_amount;
	float line = (d.b - min(d.g, d.b)) * line_amount;
	// teintes passées par plaques
	float worn = fade * (0.55 + 0.45 * smoothstep(0.30, 0.80, texture(noise_tex, UV * 1.3).r));
	vec3 base = mix(mix(color, mix(color_zone, color, worn * 0.30), zone), mix(color_line, color, worn * 0.25), line);
	// le relief éclaircit ou fonce la teinte, sans jamais la remplacer ; une pièce cousue est d'un autre tissu, plus lisse
	float relief = clamp(1.0 + (d.r - 0.5) * 2.0 * detail_amount * (1.0 - 0.6 * patch), 0.35, 1.6);
	base = mix(base, color_patch, patch) * relief;
	base = mix(base, color_thread, thread);
	// la terre ternit et brunit le tissu
	base = mix(base, base * color_dirt * 1.25, w.r * wear_amount);
	// une lumière éteinte : un verre terne, sans éclat
	vec3 glass = mix(color_light * 0.42 + vec3(0.10), color_light, 1.0 - asleep);
	ALBEDO = mix(base, glass, glow);
	// lumière douce qui respire lentement
	EMISSION = color_light * lit * light_energy * (0.85 + 0.15 * sin(TIME * 1.3));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
#include "light.gdshaderinc"

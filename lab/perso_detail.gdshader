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
void fragment() {
	vec3 d = texture(detail_tex, UV).rgb;
	float lit = min(d.g, d.b) * light_amount;
	float zone = (d.g - min(d.g, d.b) * step(0.001, line_amount + light_amount)) * zone_amount;
	float line = (d.b - min(d.g, d.b)) * line_amount;
	vec3 base = mix(mix(color, color_zone, zone), color_line, line);
	// le relief éclaircit ou fonce la teinte, sans jamais la remplacer
	ALBEDO = mix(base * clamp(1.0 + (d.r - 0.5) * 2.0 * detail_amount, 0.35, 1.6), color_light, lit);
	// lumière douce qui respire lentement
	EMISSION = color_light * lit * light_energy * (0.85 + 0.15 * sin(TIME * 1.3));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
#include "light.gdshaderinc"

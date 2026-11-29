// Cosse portée dans le dos : coque en aplat, sillons qui luisent doucement entre ses écailles.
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
uniform vec3 glow_color : source_color = vec3(0.6, 1.0, 0.85);
uniform float glow_energy = 2.0;
uniform float seams = 4.0;      // nombre de sillons autour de la cosse
varying float ly;
void vertex() {
	ly = VERTEX.y;
}
void fragment() {
	// UV.x : tour de la cosse (0 à 1), UV.y : du haut (0) vers la pointe (1)
	vec3 c = mix(color, color_top, smoothstep(0.75, 0.05, UV.y));
	float a = UV.x + 0.10 * sin(UV.y * 3.1416) + 0.5 / seams;
	float d = abs(fract(a * seams) - 0.5) / seams;
	float aa = fwidth(a) * 1.2;
	float open = sin(3.1416 * clamp(UV.y * 1.08, 0.0, 1.0));
	float line = (1.0 - smoothstep(0.006 * open, 0.006 * open + aa, d)) * step(0.02, open);
	// l'écaille s'assombrit un peu en approchant du sillon : on lit le volume
	c *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.035, d)) * open;
	c *= 1.0 + (texture(noise_tex, UV * vec2(5.0, 3.0)).r - 0.5) * 0.08;
	ALBEDO = mix(c, glow_color, line);
	EMISSION = glow_color * line * glow_energy * (0.8 + 0.2 * sin(TIME * 1.2 + UV.y * 5.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
#include "light.gdshaderinc"

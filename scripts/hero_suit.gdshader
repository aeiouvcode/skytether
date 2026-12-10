// C38 canary 3b: hero suit material with a warm amber edge term.
// The amber reads as light catching the suit at grazing angles - it is a fresnel falloff on the
// silhouette, not a halo: no bloom, no outline pass, no screen-space filter, no constant glow.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo : source_color = vec4(0.08, 0.09, 0.11, 1.0);
uniform float roughness_v : hint_range(0.0, 1.0) = 0.62;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.15;
uniform vec4 rim_color : source_color = vec4(1.0, 0.64, 0.18, 1.0);
uniform float rim_power : hint_range(1.0, 8.0) = 4.0;   // tight falloff keeps it on the edge
uniform float rim_strength : hint_range(0.0, 2.0) = 0.65;

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	float grazing = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION = rim_color.rgb * pow(grazing, rim_power) * rim_strength;
}

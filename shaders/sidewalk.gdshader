shader_type spatial;
render_mode diffuse_lambert;

// Sidewalk slab: flat concrete with baked contact AO hugging block-interior edges.
// Buildings fill their lots to within ~1.5 m of the block rect edge, so a darkened
// band around that edge reads as ambient occlusion at building bases.
uniform float pitch = 80.0;
uniform float half_extent = 360.0;

varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = wpos.xz;
	// block interior spans [10, 70] inside each 80 m cell (streets take the rest)
	float fx = mod(p.x + half_extent, pitch);
	float fz = mod(p.y + half_extent, pitch);
	// distance to the nearest block-interior edge line, either side of it
	float dx = min(abs(fx - 10.0), abs(fx - 70.0));
	float dz = min(abs(fz - 10.0), abs(fz - 70.0));
	float edge = min(dx, dz);
	float ao = mix(0.62, 1.0, smoothstep(0.0, 2.2, edge));
	float grain = hash(floor(p * 2.0));
	vec3 col = vec3(0.6, 0.6, 0.58) * (0.92 + 0.08 * grain);
	ALBEDO = pow(col * ao, vec3(2.2));
	ROUGHNESS = 0.9;
}

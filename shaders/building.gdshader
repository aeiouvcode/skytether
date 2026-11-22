shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Procedural facade: window grid in world space, per-instance style/seed.
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 cust;
varying vec3 bcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cust = INSTANCE_CUSTOM;
	bcol = COLOR.rgb;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 n = normalize(wnrm);
	int style = int(cust.r * 4.0 + 0.5);
	float seed = cust.g * 97.0;
	float top = cust.b * 200.0;
	if (n.y > 0.5) {
		float g = hash(floor(wpos.xz * 1.5));
		ALBEDO = pow(vec3(0.40, 0.395, 0.39) * (0.85 + 0.15 * g), vec3(2.2));
		ROUGHNESS = 0.95;
	} else {
		float u = abs(n.x) > 0.5 ? wpos.z : wpos.x;
		float y = wpos.y;
		float fh = 3.6;
		float ww = 3.0;
		if (style == 3) { fh = 4.2; ww = 1.6; }
		if (style == 1) { ww = 2.6; }
		vec2 cell = vec2(u / ww, y / fh);
		vec2 id = floor(cell) + seed;
		vec2 f = fract(cell);
		float win;
		if (style == 3) {
			win = step(0.1, f.y) * step(f.x, 0.93);
		} else {
			win = step(0.24, f.x) * step(f.x, 0.76) * step(0.24, f.y) * step(f.y, 0.80);
			// bay rhythm: openings grouped in pairs, a solid pier every third column
			win *= step(fract(floor(cell.x) / 3.0), 0.5);
		}
		float h = hash(id);
		vec3 wall = bcol * (0.9 + 0.12 * hash(vec2(id.y, seed)));
		// brick coursing (masonry styles): close-range tone breakup, faded per-axis before it can shimmer
		if (style != 3) {
			float cy = y / 0.62;
			float cfw = max(fwidth(cy), fwidth(u / 1.4));
			float course = hash(vec2(floor(cy), floor(u / 1.4) + seed));
			wall *= mix(0.94 + 0.12 * course, 1.0, smoothstep(0.05, 0.3, cfw));
		}
		float sky = clamp(y / 140.0, 0.0, 1.0);
		// restrained glass: narrow tint range; lit windows are rare and cluster per floor
		vec3 glass = mix(vec3(0.13, 0.18, 0.25), vec3(0.50, 0.63, 0.76), 0.35 + 0.3 * h * h + 0.2 * sky);
		if (style == 3) glass = mix(vec3(0.2, 0.3, 0.38), vec3(0.55, 0.7, 0.82), 0.3 + 0.4 * h * 0.5 + 0.3 * sky);
		// lit windows: style 3 keeps the original scatter; masonry is rare + floor-clustered (C18)
		if (style == 3) { if (h > 0.94) glass = vec3(0.78, 0.7, 0.52); }
		else if (h > 0.975 && hash(vec2(id.y, seed * 1.3)) > 0.45) glass = vec3(0.78, 0.7, 0.52);
		float fw = max(fwidth(cell.x), fwidth(cell.y));
		// masonry cover target = new paired-bay occupancy (~0.194), not the old full-grid 0.29 (C19)
		float cover = (style == 3) ? 0.83 : 0.194;
		win = mix(win, cover, smoothstep(0.25, 0.7, fw));
		vec3 col = mix(wall, glass, win);
		// window interior structure (masonry): mullion + transom turn flat tint into panes, fwidth-faded like coursing
		if (style != 3) {
			float mfw = smoothstep(0.05, 0.3, max(fwidth(cell.x), fwidth(cell.y)));
			float pane = max(1.0 - smoothstep(0.015, 0.04, abs(f.x - 0.5)), 1.0 - smoothstep(0.015, 0.04, abs(f.y - 0.55)));
			col = mix(col, col * 0.5, pane * win * (1.0 - mfw));
		}
		// spandrel band under each opening - floor rhythm reads before texture (fades with distance like coursing)
		if (style != 3) {
			float cy2 = y / 0.62;
			float det = smoothstep(0.05, 0.3, max(fwidth(cy2), fwidth(u / 1.4)));
			float span = step(f.y, 0.24) * (1.0 - win) * (1.0 - det);
			col = mix(col, wall * 0.82, span * 0.85);
		}
		// window frame: darker reveal at the opening edge, masonry styles only
		if (style != 3) {
			float edge = min(min(f.x - 0.24, 0.76 - f.x), min(f.y - 0.24, 0.80 - f.y));
			float frame = clamp(edge / 0.06, 0.0, 1.0);
			col = mix(col * 0.6, col, mix(1.0, frame, win));
		}
		float rough = mix(0.88, 0.12, win);
		float metal = mix(0.0, 0.25, win);
		// floor ledge lines on masonry
		if (style != 3) {
			float ledge = step(0.93, f.y);
			col = mix(col, wall * 1.15, ledge * (1.0 - win));
		}
		// cornice just under the roof
		float cor = step(top - 1.2, y);
		col = mix(col, wall * 0.75, cor);
		// ground floor storefronts: pilasters between units, one recessed entrance bay per face
		if (y < 5.0) {
			float unit = floor(u / 6.5);
			float sf = step(0.1, fract(u / 6.5)) * step(0.5, y) * step(y, 4.0);
			float band = step(4.0, y) * step(y, 4.9);
			col = mix(bcol * 0.55, vec3(0.1, 0.12, 0.14), sf);
			col = mix(col, vec3(0.16, 0.2, 0.22), band);
			float sguard = (style == 3) ? 0.0 : 1.0;
			float pil = step(fract(u / 6.5), 0.08) * step(0.5, y) * sguard;
			col = mix(col, bcol * 0.7, pil);
			// awning with per-storefront colour variety
			float awn = step(3.3, y) * step(y, 3.95);
			float ah = hash(vec2(unit, seed * 1.7));
			vec3 acol = mix(vec3(0.5, 0.14, 0.12), vec3(0.12, 0.32, 0.36), step(0.5, ah));
			if (ah > 0.8) { acol = vec3(0.55, 0.42, 0.15); }
			col = mix(col, acol, awn * 0.9);
			// recessed entrance: CPU-reproducible pick - mod(unit,7) == floor(cust.g*7) (C21);
			// reads as a glazed double door with lintel/jamb shading - shading-only depth, no geometry
			float chosen = floor(cust.g * 7.0);
			float entr = step(abs(mod(unit, 7.0) - chosen), 0.1) * step(0.4, y) * step(y, 3.3) * sguard;
			if (entr > 0.5) {
				float fu2 = fract(u / 6.5);
				// dark recessed interior (depth cue, shading only - no geometry)
				col = mix(col, vec3(0.05, 0.065, 0.08), 0.92);
				// bright metal door frame: bay edges + center split + handle rail - contrast is what makes it read
				float frame = max(max(1.0 - smoothstep(0.03, 0.07, fu2 - 0.1), 1.0 - smoothstep(0.03, 0.07, 1.0 - fu2)),
					1.0 - smoothstep(0.008, 0.02, abs(fu2 - 0.55)));
				float rail = 1.0 - smoothstep(0.03, 0.06, abs(y - 1.05));
				col = mix(col, vec3(0.72, 0.75, 0.78), clamp(frame + rail, 0.0, 1.0));
				col *= 1.0 - 0.35 * smoothstep(2.9, 3.25, y);   // lintel shadow at the door head
			}
			rough = mix(0.8, 0.15, sf);
			metal = 0.0;
		}
		// baked base AO: darker, tighter contact gradient at street level
		col *= mix(0.55, 1.0, smoothstep(0.0, 6.0, y));
		ALBEDO = pow(col, vec3(2.2));
		ROUGHNESS = rough;
		METALLIC = metal;
	}
}

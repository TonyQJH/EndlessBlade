shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// One tile of seamless noise, shared by all schools. The CPU supplies local
// effect age (not TIME), so hit stop and pause also stop the moving detail.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying flat vec4 effect; // Shape, age, variation, gain (see spell_batch.gd).

void vertex() {
	effect = INSTANCE_CUSTOM;
}

float turbulence(vec2 p) {
	return texture(grain, p).r * 0.68 + texture(grain, p * 2.73 + 0.35).r * 0.32;
}

mat2 twist(float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	float r2 = dot(p, p);
	float r = sqrt(r2);
	float edge = 1.0 - smoothstep(0.79, 1.0, r);
	int shape = int(effect.x + 0.5);
	float t = effect.y;
	float seed = effect.z;
	vec3 tint = COLOR.rgb;
	vec3 rgb = vec3(0.0);
	float cover = 0.0;

	if (shape == 0) { // Soft bloom, including a small hot core.
		rgb = tint * edge * edge / (1.0 + 10.0 * r2);
	} else if (shape == 1) { // White-hot wire inside a softer coloured sheath.
		float y = length(vec2(p.y, 2.9 * max(0.0, abs(p.x) - 0.86)));
		float tip = 1.0 - smoothstep(0.74, 1.0, abs(p.x));
		rgb = (tint * (exp2(-10.0 * y) + 0.22 * exp2(-5.0 * y * y))
			+ mix(tint, vec3(1.0), 0.74) * exp2(-450.0 * y * y)) * tip;
	} else if (shape == 2) { // Glint.
		vec2 q = abs(p);
		float rays = exp2(-42.0 * min(q.x, q.y)) * (1.0 - min(r, 1.0));
		rgb = tint * (rays + 0.38 * exp2(-8.0 * r2)) + vec3(1.0) * exp2(-120.0 * r2);
	} else if (shape == 3) { // Fuel rising through curled tongues of fire.
		vec2 flow = vec2(p.x * 0.18 + seed, p.y * 0.16 - t * 0.56);
		float n = turbulence(flow);
		float curl = turbulence(flow.yx + vec2(t * 0.14, 0.23)) - 0.5;
		vec2 q = vec2(p.x + curl * (1.14 + p.y * 0.82), p.y + 0.14);
		q.x *= 1.35 + p.y * 0.48;
		float fuel = (0.83 - length(q)) + (n - 0.52) * 1.50 - p.y * 0.14;
		float hot = smoothstep(0.08, 1.04, fuel);
		cover = edge * smoothstep(-0.035, 0.22, fuel);
		rgb = cover * (vec3(1.25, 0.056, 0.001) * (0.29 + hot)
			+ vec3(1.3, 0.64, 0.024) * hot * hot + vec3(1.3, 1.5, 0.75) * pow(hot, 7.0));
	} else if (shape == 4) { // Dark vapour lobes, lit from the rim.
		vec2 flow = twist(seed + 1.7 * t * (1.0 - r)) * p * 0.24 + vec2(seed, -t * 0.15);
		float n = turbulence(flow + 0.18 * texture(grain, flow.yx).rg);
		float density = 0.74 - r + (n - 0.50) * 1.28;
		cover = edge * smoothstep(-0.12, 0.50, density);
		float curl = exp2(-13.0 * abs(density - 0.20));
		rgb = tint * (cover * (0.032 + 0.55 * n * n) + edge * curl * (0.20 + 0.54 * n));
	} else if (shape == 5 || shape == 6) { // Outward combustion / inward eclipse.
		bool eclipse = shape == 6;
		float turn = eclipse ? t * 3.7 + r * 4.8 : -t * 2.3 - r * 2.9;
		vec2 q = twist(turn) * p;
		float n = turbulence(q * 0.33 + vec2(seed, -0.22 * t));
		float filaments = turbulence(q * 0.89 - vec2(0.4 * t, seed));
		float band = r - (eclipse ? 0.39 : 0.625) + 0.26 * (n - 0.5) + 0.14 * (filaments - 0.5);
		float ridge = exp2(-19.0 * abs(band));
		float veil = edge * smoothstep(0.25, 0.84, n + 0.36 * filaments - abs(band));
		if (eclipse) {
			float pupil = 1.0 - smoothstep(-0.068, 0.018, band);
			cover = max(pupil, veil * 0.94);
			rgb = vec3(0.003, 0.001, 0.012) * pupil + tint * (veil * 0.40 * (1.0 - pupil) + ridge * 1.84)
				+ vec3(1.0, 0.32, 0.68) * ridge * ridge;
		} else {
			veil *= smoothstep(0.30, 0.56, r);
			float fuel = 1.0 - 0.68 * smoothstep(0.35, 0.68, p.y);
			cover = fuel * veil * 0.72;
			rgb = fuel * (vec3(1.31, 0.076, 0.001) * veil + vec3(3.2, 1.15, 0.078) * ridge
				+ vec3(1.4, 1.5, 0.93) * ridge * ridge);
		}
	} else if (shape == 7) { // Viscous droplets.
		float lip = 1.0 - smoothstep(0.0, 0.20, abs(r - 0.67));
		cover = 0.84 * (1.0 - smoothstep(0.58, 0.80, r));
		rgb = tint * (0.055 * cover + lip * (0.54 - 0.43 * p.y));
		rgb += vec3(1.0, 1.4, 0.75) * exp2(-40.0 * dot(p + vec2(0.22, -0.36), p + vec2(0.22, -0.36)));
	} else if (shape == 8) { // Traveling wave along the floor.
		float n = turbulence(p * 0.63);
		float wave = abs(r - 0.78 + 0.12 * (n - 0.5));
		rgb = tint * edge * n * n * (2.0 * exp2(-61.0 * wave) + 0.66 * exp2(-11.0 * wave));
	} else if (shape == 9) { // The shield's rim is re-forged sector by sector.
		float angle = atan(p.y, p.x + 0.00001);
		float notch = abs(fract((angle + 0.54 * t) * (12.0 / TAU)) - 0.5);
		float rim = abs(r - 0.685);
		float lip = exp2(-125.0 * abs(r - 0.79));
		float engraving = abs(0.072 - abs(r - 0.74) - 0.40 * notch);
		float lock = exp2(-117.0 * rim) + 0.44 * lip + 0.85 * exp2(-156.0 * engraving);
		float sweep = exp2(-33.0 * abs(r - 1.15 + 1.5 * t));
		cover = 0.15 * edge * smoothstep(0.35, 0.75, r);
		rgb = edge * (tint * (0.85 * exp2(-14.0 * rim) + sweep + 0.08 * r)
			+ vec3(0.68, 1.24, 2.0) * lock);
	} else if (shape == 10) { // Shaft of sunlight with moving, parallel strands.
		float noise = turbulence(vec2(p.x * 0.61 + seed, p.y * 0.026 + t * 0.22));
		float fall = max(0.0, 1.0 - abs(p.x));
		float fade = 1.0 - smoothstep(0.60, 1.0, abs(p.y));
		rgb = tint * (noise * noise * fall * fall + 0.21 * exp2(-52.0 * abs(p.x))) * fade;
	} else { // Solid ice: vertex tint encodes the cut and internal reflections.
		float frost = turbulence(UV * 0.74 + seed);
		float seam = 1.0 - smoothstep(0.0, 0.072, min(UV.x, 1.0 - UV.x));
		cover = 0.82 + 0.18 * frost;
		rgb = tint * (0.13 + 0.92 * frost) + vec3(0.30, 0.64, 0.95) * seam;
	}
	// Zero coverage gives additive light. Smoke, crystal and the void's pupil
	// can also absorb the scene behind them without sampling the screen.
	ALBEDO = rgb * effect.w;
	ALPHA = min(1.0, cover * effect.w);
}

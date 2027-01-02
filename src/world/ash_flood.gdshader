shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

// Local to the sluice. The wave front, foam and chain break are all on
// the cut's clock, including when the current chapter is fast-forwarded.
uniform float clock;
uniform float pressure = 1.0;
uniform float course = 1.0;
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 sheet;

void vertex() {
	vec2 p = VERTEX.xz;
	float t = clock * course;
	float wave = sin(p.y * 4.5 - 8.8 * t + 1.5 * sin(p.x * 3.7 - t));
	wave += 0.55 * sin(p.x * 7.1 + p.y * 5.1 - t * 7.0);
	wave += 0.48 * cos(p.x * 9.3 - p.y * 11.0 + t * 12.2);
	float head = exp(-abs(p.y - 0.31) * 1.6);
	VERTEX.y += pressure * (0.042 * wave + 0.11 * head);
	sheet = vec3(p, wave + 1.35 * head);
}

void fragment() {
	float t = clock * course;
	float channel = step(0.0, -course) * smoothstep(-2.0, 2.0, -sheet.y);
	float shade = 1.0 - 0.91 * smoothstep(2.6, 6.68, -sheet.y);
	vec2 a = sheet.xy * vec2(0.45 + channel * 0.44, 0.23) - vec2(0.02, 0.54) * t;
	vec2 b = sheet.yx * vec2(0.21, 0.86) - vec2(0.41, -0.08) * t;
	vec3 n1 = texture(ripples, a).xyz;
	vec3 n2 = texture(ripples, b + n1.xy * 0.18).xyz;
	float white = smoothstep(1.25, 2.75, sheet.z + 2.6 * (n2.x + n1.y - 1.0)) * pressure;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	NORMAL_MAP = mix(n1, n2, 0.45);
	NORMAL_MAP_DEPTH = 0.7 + pressure * 1.2;
	ALBEDO = mix(vec3(0.016, 0.084, 0.12), vec3(0.5, 0.79, 0.84), white) * shade;
	EMISSION = vec3(0.046, 0.18, 0.27) * (0.16 + white + fresnel * 0.48) * shade;
	METALLIC = 0.34 * shade;
	ROUGHNESS = 0.19 + white * 0.43 + (1.0 - shade) * 0.3;
	SPECULAR = 0.68 * shade;
}

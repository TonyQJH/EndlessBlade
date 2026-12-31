shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xz, vec2(3.51, 2.17));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float tongue(vec2 p, float speed, float t) {
	float y = p.y * (1.07 + 0.09 * sin(t * speed));
	float bend = sin(y * 7.0 - t) * 0.12 + sin(y * 14.0 - t * 1.46) * 0.05;
	float width = max(0.001, (1.0 - y) * (0.28 + 0.30 * sin(y * 4.0)));
	return (1.0 - smoothstep(0.57, 1.0, abs(p.x - y * bend) / width))
			* smoothstep(0.0, 0.13, y) * (1.0 - smoothstep(0.68, 0.99, y));
}

void fragment() {
	vec2 uv = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME * 6.2 + phase;
	float body = tongue(uv, 1.0, t);
	body += tongue(vec2(uv.x * 1.65 - 0.26, uv.y * 1.32), 1.8, t + 1.2) * 0.7;
	float core = tongue(vec2(uv.x * 1.84, uv.y * 1.67), 1.4, t - 0.5);
	float halo = max(0.0, 1.0 - length(vec2(uv.x, (uv.y - 0.32) * 1.82)));
	ALBEDO = vec3(1.0, 0.22, 0.035) * (body + 0.24 * halo * halo) + core * vec3(1.0, 0.88, 0.32);
	ALPHA = min(1.0, body + core + halo) * smoothstep(0.0, 0.06, uv.y);
}

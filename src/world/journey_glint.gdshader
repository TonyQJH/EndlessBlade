shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// Perspective-sized flecks: the ironwork and the knight can occlude them.
uniform vec3 tint : source_color;
uniform float flare = 0.0;
uniform float power = 1.0;
uniform bool shaft = false;

void vertex() {
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	if (shaft) {
		up = normalize(MODEL_MATRIX[1].xyz);
		right = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r = max(0.0, 1.0 - length(p));
	float star = pow(max(0.0, 1.0 - min(p.x, p.y)), 27.0) * r;
	float a = r * r * r + flare * star;
	if (shaft) {
		a = pow(max(0.0, 1.0 - p.x / max(0.05, 1.0 - 0.65 * UV.y)), 2.0);
		a *= UV.y * smoothstep(0.0, 0.15, 1.0 - UV.y);
	}
	ALBEDO = tint * power;
	ALPHA = a;
}

shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, unshaded;

// A broken sheet of runoff between the stone ribs. Anchor the filaments
// in world height so the pattern flows continuously across adjacent bays.
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float x = UV.x;
	float t = height * 3.7 + TIME * 10.4;
	float flow = 0.52 + 0.25 * sin(t + x * 25.0) + 0.22 * cos(t * 1.34 + x * 71.0);
	float streak = sin(x * 92.0 + sin(x * 47.0) + 0.65 * sin(t * 0.37));
	float edge = smoothstep(0.0, 0.22, x) * smoothstep(0.0, 0.22, 1.0 - x);
	ALBEDO = mix(vec3(0.015, 0.072, 0.105), vec3(0.38, 0.78, 0.95), flow * flow);
	ALPHA = edge * (0.11 + 0.44 * flow + 0.24 * max(streak, 0.0));
}

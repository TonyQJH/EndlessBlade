shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

// Local-space falloff stays attached to the boots as the inspector turns.
// Do not paint a disk at the edge of the space reserved for codex footwork.
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	vec2 d = ground * vec2(1.52, 1.75);
	float r = dot(d, d);
	ALBEDO = vec3(0.001, 0.002, 0.004);
	ALPHA = 0.74 * (1.0 - smoothstep(0.0, 0.92, r));
}

shader_type canvas_item;
render_mode unshaded;

// Tint only the periphery. No screen copy, blur or clock of its own.
uniform float focus : hint_range(0.0, 1.0);
uniform float hurt : hint_range(0.0, 1.0);
uniform vec2 incoming;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rim = 1.0 - (1.0 - p.x * p.x) * (1.0 - p.y * p.y);
	float edge = smoothstep(0.27, 1.0, rim);
	float side = smoothstep(-0.70, 0.83, dot(p, incoming));
	float damage = hurt * (0.17 + 0.63 * side);
	vec3 dark = mix(vec3(0.015, 0.052, 0.093), vec3(0.13, 0.34, 0.42),
		smoothstep(0.88, 1.0, rim) * 0.58);
	vec3 red = mix(vec3(0.21, 0.015, 0.025), vec3(0.83, 0.16, 0.052), side * edge);
	float cool = 0.54 * focus;
	COLOR = vec4(mix(dark, red, damage / max(0.001, cool + damage)),
		edge * min(0.83, cool + damage));
}

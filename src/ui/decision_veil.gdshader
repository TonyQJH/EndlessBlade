shader_type canvas_item;
render_mode unshaded;

// Attached only while a decision interrupts the world. In live combat
// there is no back-buffer copy, and the rune pad never defocuses a tell.
uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec3 room = textureLod(behind, SCREEN_UV, 2.65).rgb;
	float luma = dot(room, vec3(0.21, 0.72, 0.07));
	float vig = 1.0 - smoothstep(0.25, 0.73, length(UV - 0.5));
	vec3 coloured = mix(vec3(luma), room, 0.67);
	COLOR = vec4(coloured * (0.21 + 0.32 * vig) + vec3(0.009, 0.021, 0.033), 1.0);
}

shader_type canvas_item;
render_mode unshaded;

// A backlit stone niche with a brass armillary scale etched into the wall.
// Texture and light stay fixed while the object turns in front of them.
uniform sampler2D masonry : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 light_color : source_color = vec3(0.42, 0.63, 0.71);
uniform float aspect = 1.0;

float line_at(float v, float thickness) {
	return 1.0 - smoothstep(thickness, thickness + 0.0018, abs(v));
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.49)) * vec2(aspect, 1.0);
	vec2 stone_uv = p * 0.75 + vec2(0.51, 0.46);
	float stones = texture(masonry, stone_uv).r;
	float patina = texture(masonry, stone_uv * 0.29 + 0.23).r;
	float light = exp(-dot(p, p) * 5.3);
	float top = (1.0 - smoothstep(0.0, 0.44, abs(p.x + p.y * 0.43 + 0.09))) * (1.0 - UV.y);
	vec3 iron = vec3(0.034, 0.053, 0.071);
	vec3 col = iron + light_color * (0.16 + 0.60 * patina + 0.32 * stones) * (light + top * 0.5);
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float arc = line_at(radius - 0.388, 0.0006) + 0.5 * line_at(radius - 0.372, 0.0004);
	float tick = smoothstep(0.982, 1.0, cos(angle * 72.0));
	arc += tick * line_at(radius - 0.381, 0.005);
	arc += smoothstep(0.992, 1.0, cos(angle * 8.0)) * line_at(radius - 0.371, 0.021);
	col += vec3(0.59, 0.46, 0.28) * min(1.0, arc) * (0.16 + 0.44 * patina);
	col += vec3(0.24, 0.12, 0.04) * smoothstep(0.58, 0.98, UV.y) * light;
	float edge = smoothstep(0.0, 0.13, min(UV.x, 1.0 - UV.x)) * smoothstep(0.0, 0.17, min(UV.y, 1.0 - UV.y));
	COLOR = vec4(mix(iron, col, edge), 1.0);
}

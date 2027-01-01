shader_type canvas_item;
render_mode unshaded;

// The lettering remains live type. Work in label space, not atlas UVs:
// the burnish and pitting should run uninterrupted across different glyphs.
uniform sampler2D iron : repeat_enable, filter_linear_mipmap;
varying vec2 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	float h = clamp((point.y - 26.0) / 162.0, 0.0, 1.0);
	float scratches = texture(iron, point * 0.0024).r;
	vec3 brass = mix(vec3(1.00, 0.97, 0.83), vec3(0.77, 0.56, 0.30), h);
	brass += vec3(0.17, 0.17, 0.16) * (1.0 - smoothstep(0.01, 0.22, abs(h - 0.45)));
	float glint = 1.0 - smoothstep(0.0, 98.0, abs(point.x - point.y * 0.48 - (mod(TIME * 98.0, 1700.0) - 280.0)));
	COLOR.rgb *= brass * (0.72 + 0.73 * scratches) + 0.22 * glint;
}

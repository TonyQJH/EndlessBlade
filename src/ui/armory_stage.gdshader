shader_type canvas_item;
render_mode unshaded;

// A single panorama spans the whole interface. The clear part of the sky
// follows the actual model viewport, even when the side columns change size.
uniform sampler2D landscape : source_color, repeat_disable, filter_linear;
uniform vec2 opening = vec2(0.5, 0.43); // centre and width, in screen fractions
uniform float aspect = 1.778;
uniform float lit = 1.0;
uniform vec3 light_color : source_color = vec3(0.76, 0.85, 0.91);
uniform float orbit = 0.0;

float ash(vec2 p, float t) {
	vec2 cell = vec2(p.x + 0.22 * p.y, p.y) * 12.0 + vec2(73.3, t * 0.57 + 126.7);
	vec3 h = fract(floor(cell).xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	vec3 id = fract((h.xxy + h.yzz) * h.zyx);
	vec2 d = fract(cell) - (0.16 + 0.68 * id.xy);
	d.x += 0.09 * sin(17.0 * id.y + t * 1.4);
	d.y *= 0.58;
	float r = dot(d, d);
	float spark = 1.0 - smoothstep(0.0, 0.00094, r);
	return (spark + 0.14 * (1.0 - smoothstep(0.0, 0.011, r))) * id.z * id.z;
}

void fragment() {
	vec2 p = vec2((UV.x - opening.x) * aspect, UV.y);
	float offset = 0.023 * orbit * (1.0 - smoothstep(0.48, 0.79, p.y));
	float scale = clamp(0.78 / (opening.y * aspect), 0.91, 1.22);
	vec2 uv = vec2(0.5 + (p.x * scale + offset) * 0.46875, p.y);
	vec3 scene = texture(landscape, uv).rgb;
	float side = abs(UV.x - opening.x) / opening.y;
	float exposure = (1.0 - smoothstep(0.29, 0.58, side)) * lit;
	float shade = smoothstep(0.015, 0.21, p.y) * (1.0 - smoothstep(0.78, 1.0, p.y));
	exposure *= mix(shade, 1.0, smoothstep(0.7, 0.94, opening.y));
	vec3 ink = vec3(0.016, 0.030, 0.044) + scene * mix(0.11, 0.18, lit);
	ink += vec3(0.026, 0.032, 0.036) * (1.0 - abs(2.0 * p.y - 1.0));
	scene *= vec3(1.0) + (light_color - vec3(0.76, 0.85, 0.91)) * 0.48;
	float cinders = ash(p, TIME) + 0.64 * ash(p * 1.69, TIME + 80.0);
	float wind = (1.0 - smoothstep(0.79, 0.93, p.y)) * smoothstep(0.34, 0.74, p.y);
	scene += vec3(1.4, 0.65, 0.19) * cinders * wind;
	COLOR = vec4(mix(ink, scene, exposure), 1.0);
}

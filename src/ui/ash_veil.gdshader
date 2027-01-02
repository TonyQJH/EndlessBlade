shader_type canvas_item;
render_mode unshaded;

// Two depths of windblown cinders, and a cool toe to the shadows. The
// inscriptions and subtitles are drawn afterwards, outside the grade.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float title : hint_range(0, 1) = 0.0;
uniform float fire : hint_range(0, 3) = 1.0;
uniform float dawn : hint_range(0, 1) = 0.0;
uniform float matte : hint_range(0, 0.15) = 0.0;
uniform float rain : hint_range(0, 1) = 0.0;
uniform float toll : hint_range(0, 1) = 0.0;
uniform float clock = 0.0;

vec3 seed(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yxz + 33.33);
	return fract((h.xxy + h.yzz) * h.zyx);
}

float cinders(vec2 p, float t, float blur) {
	vec2 cells = vec2(p.x + p.y * 0.29, p.y) * 11.0 + vec2(0.0, t);
	vec3 id = seed(floor(cells));
	vec2 d = fract(cells) - 0.22 - 0.56 * id.xy;
	d.x += 0.14 * sin(id.y * 25.0 + t * 1.8);
	d.x += d.y * (0.36 * sin(id.x * 60.0 - t));
	d.y *= 0.48 + id.x * 0.35;
	float r = dot(d, d) / blur;
	float mote = 1.0 - smoothstep(0.0, 0.00056, r);
	float halo = 0.17 * (1.0 - smoothstep(0.0, 0.012, r));
	return (halo + mote) * id.z * id.z * (0.63 + 0.37 * cos(t * 5.0 + id.z * 97.0));
}

float streaks(vec2 p, float depth) {
	vec2 cells = vec2(p.x - p.y * 0.31, p.y - clock * depth * 2.4) * vec2(83.0, 6.4) / depth;
	vec3 id = seed(floor(cells));
	vec2 d = (fract(cells) - 0.28 - id.xy * 0.44) * vec2(14.0, 3.8);
	return (1.0 - smoothstep(0.0, 1.0, dot(d, d))) * pow(id.z, 4.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 p = uv - vec2(0.5 + 0.14 * title, 0.47);
	float vignette = smoothstep(0.046, 0.56, dot(p, p));
	vec3 c = textureLod(scene, uv - p * (toll * 0.055), 0.0).rgb;
	c = max(vec3(0.0), (c - 0.115) * 1.11 + 0.093);
	c = mix(c, c * vec3(1.12, 0.97, 0.83) + vec3(0.057, 0.023, 0.009), dawn);
	c = mix(c, vec3(0.36, 0.49, 0.59) + 0.6 * c, toll);
	c = mix(c, vec3(0.008, 0.013, 0.021), 0.65 * vignette);
	float shade = 1.0 - smoothstep(0.20, 0.69, uv.x);
	c = mix(c, vec3(0.012, 0.026, 0.038), title * shade * 0.86);
	c *= 1.0 - smoothstep(0.67, 1.0, uv.y) * mix(0.76, 0.45, title);
	vec2 screen = vec2(uv.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, uv.y);
	if (rain > 0.0) {
		float drops = streaks(screen, 0.77) + 0.71 * streaks(screen + 0.32, 1.47);
		c += vec3(0.38, 0.64, 0.79) * rain * drops * 0.44;
		c *= mix(vec3(1.0), vec3(0.86, 0.99, 1.11), rain);
	}
	float ash = cinders(screen, TIME * 0.67, 0.8);
	ash += 0.56 * cinders(screen * 1.83 + 4.31, TIME * 0.85, 1.0);
	ash += 0.40 * cinders(screen * 0.52 + 2.1, TIME * 0.92, 3.6);
	float lift = smoothstep(0.1, 0.92, uv.y);
	ash *= 1.0 - title * shade * 0.67;
	c += mix(vec3(0.44, 0.63, 0.79), vec3(1.8, 0.83, 0.24), lift) * ash * fire * (0.31 + lift);
	c += (seed(floor(FRAGCOORD.xy) + floor(TIME * 14.0)).x - 0.5) * 0.024;
	float border = step(matte, min(uv.y, 1.0 - uv.y));
	COLOR = vec4(c * border, 1.0);
}

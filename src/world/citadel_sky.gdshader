shader_type sky;
render_mode use_debanding;

// Keep the warm courtyard reflections on the metal. The photograph itself
// contains modern buildings and should never appear above the battlements.
uniform sampler2D courtyard : filter_linear, repeat_enable;

float ridge(float azimuth) {
	return 0.058 * sin(azimuth * 7.0) + 0.034 * cos(azimuth * 15.0)
		+ 0.014 * sin(azimuth * 51.0) + 0.004 * cos(azimuth * 147.0);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = textureLod(courtyard, SKY_COORDS, 0.0).rgb * 0.65;
	} else {
		float y = EYEDIR.y;
		float a = SKY_COORDS.x * TAU;
		vec3 horizon = vec3(0.079, 0.112, 0.181);
		vec3 zenith = vec3(0.004, 0.009, 0.027);
		vec3 dusk = mix(zenith, horizon, exp(-4.8 * max(y, 0.0)));
		vec3 moon = normalize(vec3(0.15, 0.46, -1.0));
		float d = distance(moon, EYEDIR);
		dusk += vec3(0.22, 0.29, 0.41) * exp(-d * 7.5);
		dusk += vec3(1.24, 1.38, 1.54) * (1.0 - smoothstep(0.035, 0.038, d));
		float far_edge = 0.145 + ridge(a);
		float near_edge = 0.047 + ridge(a + 2.3);
		dusk = mix(vec3(0.023, 0.041, 0.080), dusk, smoothstep(far_edge, far_edge + 0.006, y));
		COLOR = mix(vec3(0.008, 0.016, 0.037), dusk, smoothstep(near_edge, near_edge + 0.003, y));
	}
}

shader_type spatial;

// Count the laid strands in metres from the anchor, not in stretched UVs.
varying float run;

void vertex() {
	run = (0.5 - VERTEX.y) * length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	float spin = 18.84956 * UV.x + run * 90.0;
	float braid = 0.5 + 0.5 * sin(spin);
	float fibre = 0.9 + 0.1 * cos(spin * 5.0 - run * 17.0);
	ALBEDO = mix(vec3(0.12, 0.045, 0.013), vec3(0.82, 0.50, 0.22), braid) * fibre;
	ROUGHNESS = 0.84;
	NORMAL_MAP = vec3(0.5 + 0.19 * cos(spin), 0.5 - 0.12 * cos(spin), 0.94);
}

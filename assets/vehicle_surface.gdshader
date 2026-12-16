shader_type spatial;
// Panel seams and flush heat-shield tiles. Values stay close to the original look.
uniform bool heat_shield = false;
varying vec3 local;

float tile_hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void vertex() { local = VERTEX; }

void fragment() {
	float seam = smoothstep(0.025, 0.055, abs(fract(local.y * 0.5) - 0.5));
	float fine = smoothstep(0.015, 0.035, abs(fract(local.y * 2.0) - 0.5));
	bool shield = heat_shield && local.z > 0.7;
	vec3 steel = mix(vec3(0.24, 0.29, 0.32), vec3(0.58, 0.63, 0.66), seam);
	steel += vec3(0.035) * fine * seam;
	float tile = step(0.80, tile_hash(floor(local.y * 3.0) + floor(local.x * 1.5)));
	vec3 shield_col = mix(vec3(0.025, 0.03, 0.035), vec3(0.06), max(seam, tile * 0.35));
	ALBEDO = shield ? shield_col : steel;
	METALLIC = shield ? 0.15 : 0.75;
	ROUGHNESS = shield ? 0.8 : 0.38;
}
